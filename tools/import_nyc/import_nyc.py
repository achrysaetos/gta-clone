"""NYC open data -> Faultline level data for a box around the Flatiron Building.

    python3 -I tools/import_nyc/import_nyc.py CACHE_DIR OUT_JSON [AREA]

Downloads each source once into CACHE_DIR (raw Socrata JSON, never in the
repo), then crops and converts to local meters. Rerunning with a warm cache
rewrites OUT_JSON byte for byte. Sources and licenses: SOURCES.md.

Frame: origin at the center of Madison Square Park, axes on the Manhattan
street grid (measured from the avenue centerlines). +X grid east (toward the
East River along the cross streets), -Z grid north (uptown along the avenues),
+Y up. Heights are above local ground; the box is treated as flat.
"""

import json
import math
import os
import sys
import urllib.parse
import urllib.request

API = "https://data.cityofnewyork.us/resource/"
FT = 0.3048
# WGS84 query box, generous; the crop happens in grid coordinates.
QUERY = {"north": 40.7470, "south": 40.7365, "west": -73.9955, "east": -73.9810}
# Madison Square Park: the building-free block bounded by 5th Ave/Broadway,
# Madison Ave, E 23rd St and E 26th St. Origin = centroid of its curb ring.
PARK_PROBE = (40.74210, -73.98790)
# Crop boxes in grid meters. "flatiron": west of 5th Ave to east of Madison
# Ave, 21st St to 26th St, about 3x3 blocks with the Flatiron near the middle.
# "madison_square": the full default area, 6th Ave to Park Ave S and 20th St
# to 28th St, each with 30 m past the bounding street's centerline.
AREAS = {
    "flatiron": {"x0": -230.0, "x1": 150.0, "z0": -150.0, "z1": 260.0},
    "madison_square": {"x0": -425.0, "x1": 257.0, "z0": -300.0, "z1": 397.0},
}
BOX = dict(AREAS["flatiron"])

SOURCES = {
    "buildings": ("5zhs-2jue", "the_geom"),
    "centerline": ("inkn-q76z", "the_geom"),
    "sidewalks": ("52n9-sdep", "the_geom"),
    "trees": ("uvpi-gqnh", None),
    "pluto": ("64uk-42ks", None),
}


def fetch(cache):
    os.makedirs(cache, exist_ok=True)
    q = QUERY
    for name, (dataset, geom) in SOURCES.items():
        path = os.path.join(cache, name + ".json")
        if os.path.exists(path):
            continue
        if geom:
            where = "within_box(%s,%f,%f,%f,%f)" % (geom, q["north"], q["west"], q["south"], q["east"])
        else:
            where = "latitude between %f and %f and longitude between %f and %f" % (q["south"], q["north"], q["west"], q["east"])
        if name == "pluto":
            where += " and borough='MN'"
        url = API + dataset + ".json?" + urllib.parse.urlencode({"$where": where, "$limit": 50000, "$order": ":id"})
        print("fetch", name, url, file=sys.stderr)
        with urllib.request.urlopen(url, timeout=120) as r:
            rows = json.load(r)
        tmp = path + ".part"
        with open(tmp, "w") as f:
            json.dump(rows, f)
        os.replace(tmp, path)


def load(cache, name):
    with open(os.path.join(cache, name + ".json")) as f:
        return json.load(f)


class Frame:
    """WGS84 -> local tangent plane (meters east/north) -> grid (x, z)."""

    def __init__(self, lat0, lon0, bearing):
        self.lat0, self.lon0 = lat0, lon0
        a, e2 = 6378137.0, 0.00669437999014
        s = math.sin(math.radians(lat0))
        w = 1.0 - e2 * s * s
        self.m_lat = math.radians(1) * a * (1 - e2) / w ** 1.5
        self.m_lon = math.radians(1) * a / math.sqrt(w) * math.cos(math.radians(lat0))
        self.bearing = bearing
        b = math.radians(bearing)
        self.north = (math.sin(b), math.cos(b))
        self.east = (math.cos(b), -math.sin(b))

    def en(self, lon, lat):
        return ((lon - self.lon0) * self.m_lon, (lat - self.lat0) * self.m_lat)

    def xz(self, lon, lat):
        e, n = self.en(lon, lat)
        return (e * self.east[0] + n * self.east[1], -(e * self.north[0] + n * self.north[1]))


def bearing_of(frame, line):
    (x0, y0), (x1, y1) = frame.en(*line[0]), frame.en(*line[-1])
    b = math.degrees(math.atan2(x1 - x0, y1 - y0)) % 180.0
    return b, math.hypot(x1 - x0, y1 - y0)


def grid_bearing(centerline):
    """Length-weighted bearing of the avenues, the grid's north."""
    f = Frame(PARK_PROBE[0], PARK_PROBE[1], 0.0)
    sx = sy = 0.0
    for row in centerline:
        if row.get("full_street_name") not in ("5 AVE", "MADISON AVE", "PARK AVE S", "AVE OF THE AMERICAS"):
            continue
        for line in row["the_geom"]["coordinates"]:
            b, w = bearing_of(f, line)
            # Average on the doubled angle so 1 and 179 degrees agree.
            sx += w * math.cos(math.radians(2 * b))
            sy += w * math.sin(math.radians(2 * b))
    return math.degrees(math.atan2(sy, sx)) / 2.0


def in_box(p, margin=0.0):
    return BOX["x0"] - margin <= p[0] <= BOX["x1"] + margin and BOX["z0"] - margin <= p[1] <= BOX["z1"] + margin


def clip_ring(ring):
    """Sutherland-Hodgman against the box rectangle."""
    edges = [
        (lambda p: p[0] >= BOX["x0"], lambda a, b: _cut(a, b, 0, BOX["x0"])),
        (lambda p: p[0] <= BOX["x1"], lambda a, b: _cut(a, b, 0, BOX["x1"])),
        (lambda p: p[1] >= BOX["z0"], lambda a, b: _cut(a, b, 1, BOX["z0"])),
        (lambda p: p[1] <= BOX["z1"], lambda a, b: _cut(a, b, 1, BOX["z1"])),
    ]
    out = ring
    for inside, cut in edges:
        src, out = out, []
        for i, cur in enumerate(src):
            prev = src[i - 1]
            if inside(cur):
                if not inside(prev):
                    out.append(cut(prev, cur))
                out.append(cur)
            elif inside(prev):
                out.append(cut(prev, cur))
        if not out:
            return []
    return out


def _cut(a, b, axis, v):
    t = (v - a[axis]) / (b[axis] - a[axis])
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def clip_segment(a, b, margin=0.0):
    """Liang-Barsky; returns the part of a-b inside the box shrunk by margin."""
    t0, t1 = 0.0, 1.0
    dx, dz = b[0] - a[0], b[1] - a[1]
    for p, q in ((-dx, a[0] - BOX["x0"] - margin), (dx, BOX["x1"] - margin - a[0]),
                 (-dz, a[1] - BOX["z0"] - margin), (dz, BOX["z1"] - margin - a[1])):
        if p == 0:
            if q < 0:
                return None
            continue
        r = q / p
        if p < 0:
            t0 = max(t0, r)
        else:
            t1 = min(t1, r)
    if t0 >= t1:
        return None
    return ((a[0] + dx * t0, a[1] + dz * t0), (a[0] + dx * t1, a[1] + dz * t1))


def area(ring):
    return sum(ring[i - 1][0] * ring[i][1] - ring[i][0] * ring[i - 1][1] for i in range(len(ring))) / 2.0


def centroid(ring):
    a = area(ring)
    cx = cz = 0.0
    for i in range(len(ring)):
        x0, z0 = ring[i - 1]
        x1, z1 = ring[i]
        c = x0 * z1 - x1 * z0
        cx += (x0 + x1) * c
        cz += (z0 + z1) * c
    return (cx / (6 * a), cz / (6 * a))


def contains(ring, p):
    inside = False
    for i in range(len(ring)):
        (x0, z0), (x1, z1) = ring[i - 1], ring[i]
        if (z0 > p[1]) != (z1 > p[1]) and p[0] < x0 + (p[1] - z0) / (z1 - z0) * (x1 - x0):
            inside = not inside
    return inside


def tidy(ring):
    """Drops the closing duplicate and near-duplicate vertices; orients
    counter-clockwise as seen from above (+Y), i.e. negative area in x/z."""
    out = []
    for p in ring:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.05:
            out.append(p)
    if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= 0.05:
        out.pop()
    if len(out) >= 3 and area(out) > 0:
        out.reverse()
    return out


def r2(p):
    return [round(p[0], 2), round(p[1], 2)]


def convert(cache, out_path):
    centerline = load(cache, "centerline")
    bearing = grid_bearing(centerline)
    probe = Frame(PARK_PROBE[0], PARK_PROBE[1], bearing)
    sidewalks_raw = load(cache, "sidewalks")
    park_ring = None
    for row in sidewalks_raw:
        for poly in row["the_geom"]["coordinates"]:
            ring = [probe.xz(*c) for c in poly[0]]
            if contains(ring, (0.0, 0.0)):
                park_ring = ring
    assert park_ring, "Madison Square Park sidewalk ring not found at the probe point"
    shift = centroid(park_ring)
    # Re-anchor the frame so the park centroid is the origin.
    e, n = shift[0] * probe.east[0] - shift[1] * probe.north[0], shift[0] * probe.east[1] - shift[1] * probe.north[1]
    lat0 = PARK_PROBE[0] + n / probe.m_lat
    lon0 = PARK_PROBE[1] + e / probe.m_lon
    frame = Frame(lat0, lon0, bearing)

    pluto = {}
    for row in load(cache, "pluto"):
        if row.get("bbl"):
            pluto[str(int(float(row["bbl"])))] = row

    buildings = []
    source_in_box = 0
    for row in load(cache, "buildings"):
        if int(row.get("feature_code", 0)) not in (2100, 5100):
            continue
        h = float(row.get("height_roof") or 0) * FT
        polys = row["the_geom"]["coordinates"]
        rings = [tidy([frame.xz(*c) for c in poly[0]]) for poly in polys]
        rings = [r for r in rings if len(r) >= 3 and abs(area(r)) > 4.0]
        if not rings:
            continue
        main = max(rings, key=lambda r: abs(area(r)))
        if not in_box(centroid(main)):
            continue
        source_in_box += 1
        if h < 2.0:
            continue
        lot = pluto.get(str(row.get("mappluto_bbl") or row.get("base_bbl") or ""), {})
        floors = float(lot.get("numfloors") or 0)
        year = int(float(row.get("construction_year") or lot.get("yearbuilt") or 0))
        for i, ring in enumerate(rings):
            buildings.append({
                "id": "bin%s%s" % (row.get("bin", row["doitt_id"]), "" if i == 0 else "_%d" % i),
                "name": row.get("name") or "",
                "footprint": [r2(p) for p in ring],
                "height": round(h, 2),
                "ground_elev": round(float(row.get("ground_elevation") or 0) * FT, 2),
                "year": year,
                "floors": int(floors),
                "landuse": int(float(lot.get("landuse") or 0)),
                "bldgclass": lot.get("bldgclass", ""),
            })
    buildings.sort(key=lambda b: b["id"])

    blocks = []
    for row in sidewalks_raw:
        for poly in row["the_geom"]["coordinates"]:
            outer = tidy(clip_ring([frame.xz(*c) for c in poly[0]]))
            if len(outer) < 3 or abs(area(outer)) < 20.0:
                continue
            holes = []
            for hole in poly[1:]:
                h = tidy(clip_ring([frame.xz(*c) for c in hole]))
                if len(h) >= 3 and abs(area(h)) > 4.0:
                    holes.append([r2(p) for p in h])
            blocks.append({"curb": [r2(p) for p in outer], "lots": holes})
    blocks.sort(key=lambda b: (b["curb"][0][0], b["curb"][0][1]))

    streets = {}
    for row in centerline:
        if row.get("rw_type") != "1" or row.get("trafdir") in (None, "NV"):
            continue
        name = row.get("full_street_name", "")
        for line in row["the_geom"]["coordinates"]:
            pts = [frame.xz(*c) for c in line]
            for a, b in zip(pts, pts[1:]):
                seg = clip_segment(a, b)
                if not seg:
                    continue
                if row["trafdir"] == "TF":
                    seg = (seg[1], seg[0])
                streets.setdefault(name, []).append({
                    "a": r2(seg[0]), "b": r2(seg[1]), "twoway": row["trafdir"] == "TW",
                    "width": round(float(row.get("streetwidth") or 30) * FT, 2),
                    "lanes": int(row.get("number_travel_lanes") or 1),
                })
    roads = [{"name": k, "segments": sorted(v, key=lambda s: (s["a"][0], s["a"][1]))} for k, v in sorted(streets.items())]

    trees = []
    for row in load(cache, "trees"):
        if row.get("status") != "Alive":
            continue
        p = frame.xz(float(row["longitude"]), float(row["latitude"]))
        if in_box(p):
            trees.append({"id": int(row["tree_id"]), "pos": r2(p), "dbh": int(float(row.get("tree_dbh") or 0)), "species": row.get("spc_common", "")})
    trees.sort(key=lambda t: t["id"])

    lanes, junctions, crossings, corners = lane_graph(roads)
    out = {
        "lanes": lanes,
        "junctions": junctions,
        "crossings": crossings,
        "corners": corners,
        "places": places(buildings, roads),
        "frame": {"origin_lat": round(lat0, 7), "origin_lon": round(lon0, 7), "grid_bearing_deg": round(bearing, 3),
                  "x": "grid east", "z": "grid south", "units": "m"},
        "box": BOX,
        "source_counts": {"buildings_in_box": source_in_box},
        "buildings": buildings,
        "blocks": blocks,
        "roads": roads,
        "trees": trees,
    }
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w") as f:
        json.dump(out, f, separators=(",", ":"), sort_keys=True)
        f.write("\n")
    print("wrote %s: %d buildings (%d source footprints in box), %d blocks, %d roads, %d trees; grid bearing %.2f deg" % (
        out_path, len(buildings), source_in_box, len(blocks), len(roads), len(trees), bearing))


# Lane centers sit this far right of a two-way street's centerline; a one-way
# street with two or more travel lanes gets two lanes this far either side.
LANE = 1.8
# A junction zone reaches this far past the crossing street's curb.
STOP_BACK = 1.5
# Intersections closer than this are one junction.
MERGE = 18.0
# Chain ends reach this far to find the street they end on (T junctions).
REACH = 12.0


def _street_key(name):
    for p in ("E  ", "W  "):
        if name.startswith(p):
            return name[len(p):]
    return name


def _norm(v):
    n = math.hypot(v[0], v[1])
    return (v[0] / n, v[1] / n)


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1]


def _cross(a, b):
    return a[0] * b[1] - a[1] * b[0]


def street_chains(roads):
    """Each street's segments (E/W halves merged) chained into polylines in
    travel direction; a two-way street keeps one canonical direction."""
    merged = {}
    for r in roads:
        merged.setdefault(_street_key(r["name"]), []).extend(r["segments"])
    out = []
    for key in sorted(merged):
        segs = [dict(s) for s in merged[key]]
        twoway = sum(1 for s in segs if s["twoway"]) * 2 > len(segs)
        if twoway:
            ref = _norm(_sub(segs[0]["b"], segs[0]["a"]))
            for s in segs:
                if _dot(_sub(s["b"], s["a"]), ref) < 0:
                    s["a"], s["b"] = s["b"], s["a"]
        pending = segs[:]
        chains = []
        while pending:
            heads = [s for s in pending if not any(math.hypot(*_sub(s["a"], o["b"])) < 0.5 for o in pending if o is not s)]
            cur = (heads or pending)[0]
            pending.remove(cur)
            chain = [cur]
            while True:
                nxt = next((s for s in pending if math.hypot(*_sub(s["a"], chain[-1]["b"])) < 0.5), None)
                if nxt is None:
                    break
                pending.remove(nxt)
                chain.append(nxt)
            chains.append(chain)
        for k, chain in enumerate(chains):
            pts = [tuple(chain[0]["a"])] + [tuple(s["b"]) for s in chain]
            out.append({"name": key if len(chains) == 1 else "%s#%d" % (key, k), "street": key, "pts": pts, "twoway": twoway,
                        "width": max(s["width"] for s in chain), "lanes": max(s["lanes"] for s in chain)})
    return out


def _seg_hit(a0, a1, b0, b1):
    """Params (t, u) in [0, 1] where segments a and b cross, else None."""
    da, db = _sub(a1, a0), _sub(b1, b0)
    den = _cross(da, db)
    if abs(den) < 1e-9:
        return None
    w = _sub(b0, a0)
    t = _cross(w, db) / den
    u = _cross(w, da) / den
    if -1e-6 <= t <= 1 + 1e-6 and -1e-6 <= u <= 1 + 1e-6:
        return t, u
    return None


def _extended(pts, reach):
    a = _norm(_sub(pts[0], pts[1]))
    b = _norm(_sub(pts[-1], pts[-2]))
    return [(pts[0][0] + a[0] * reach, pts[0][1] + a[1] * reach)] + pts[1:-1] + [(pts[-1][0] + b[0] * reach, pts[-1][1] + b[1] * reach)] \
        if len(pts) > 2 else [(pts[0][0] + a[0] * reach, pts[0][1] + a[1] * reach), (pts[-1][0] + b[0] * reach, pts[-1][1] + b[1] * reach)]


def _crossings_of(pts, other):
    """[(arc length on pts, point, dir on pts, dir on other)] where the
    polyline pts crosses the polyline other."""
    out = []
    s0 = 0.0
    for i in range(len(pts) - 1):
        seg = math.hypot(*_sub(pts[i + 1], pts[i]))
        for k in range(len(other) - 1):
            h = _seg_hit(pts[i], pts[i + 1], other[k], other[k + 1])
            if h:
                p = (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * h[0], pts[i][1] + (pts[i + 1][1] - pts[i][1]) * h[0])
                out.append((s0 + seg * h[0], p, _norm(_sub(pts[i + 1], pts[i])), _norm(_sub(other[k + 1], other[k]))))
        s0 += seg
    return out


def _offset(pts, off):
    """Polyline shifted `off` meters to the right of travel (right = (-d.z, d.x))."""
    out = []
    for i in range(len(pts)):
        ds = []
        if i > 0:
            ds.append(_norm(_sub(pts[i], pts[i - 1])))
        if i < len(pts) - 1:
            ds.append(_norm(_sub(pts[i + 1], pts[i])))
        n = _norm((sum(-d[1] for d in ds), sum(d[0] for d in ds)))
        cos = max(_dot(n, (-ds[0][1], ds[0][0])), 0.5)
        out.append((pts[i][0] + n[0] * off / cos, pts[i][1] + n[1] * off / cos))
    return out


def _at(pts, s):
    """Point and direction at arc length s along pts."""
    for i in range(len(pts) - 1):
        seg = math.hypot(*_sub(pts[i + 1], pts[i]))
        if s <= seg or i == len(pts) - 2:
            d = _norm(_sub(pts[i + 1], pts[i]))
            return (pts[i][0] + d[0] * s, pts[i][1] + d[1] * s), d
        s -= seg


def _length(pts):
    return sum(math.hypot(*_sub(pts[i + 1], pts[i])) for i in range(len(pts) - 1))


def lane_graph(roads):
    """Directed lanes in LevelMicro._lanes() shape: nodes with pos/dir and
    entry/exit/junction flags, edges with an optional turn radius."""
    chains = street_chains(roads)
    hits = []
    for i in range(len(chains)):
        for j in range(i + 1, len(chains)):
            if chains[i]["street"] == chains[j]["street"]:
                continue
            for _, p, _, _ in _crossings_of(_extended(chains[i]["pts"], REACH), _extended(chains[j]["pts"], REACH)):
                hits.append({"p": p, "chains": {i, j}})
    junctions = []
    for h in hits:
        for j in junctions:
            if any(math.hypot(*_sub(h["p"], q)) < MERGE for q in j["pts"]):
                if all(math.hypot(*_sub(h["p"], q)) > 0.5 for q in j["pts"]):
                    j["pts"].append(h["p"])
                j["chains"] |= h["chains"]
                break
        else:
            junctions.append({"pts": [h["p"]], "chains": set(h["chains"])})
    for k, j in enumerate(junctions):
        j["id"] = "j%d" % k
        j["center"] = (sum(p[0] for p in j["pts"]) / len(j["pts"]), sum(p[1] for p in j["pts"]) / len(j["pts"]))

    nodes, edges, lanes = {}, [], []
    for ci, c in enumerate(chains):
        variants = [c["pts"]]
        if c["twoway"]:
            variants.append(c["pts"][::-1])
        for di, base_pts in enumerate(variants):
            offsets = [LANE] if c["twoway"] else ([-LANE, LANE] if c["lanes"] >= 2 else [0.0])
            for li, off in enumerate(offsets):
                pts = _offset(base_pts, off)
                length = _length(pts)
                zones = []
                for j in junctions:
                    if ci not in j["chains"]:
                        continue
                    lo = hi = None
                    for oi in j["chains"] - {ci}:
                        for t, _, d, od in _crossings_of(_extended(pts, REACH), _extended(chains[oi]["pts"], REACH)):
                            t -= REACH
                            half = (chains[oi]["width"] / 2 + STOP_BACK) / max(abs(_cross(d, od)), 0.3)
                            lo = t - half if lo is None else min(lo, t - half)
                            hi = t + half if hi is None else max(hi, t + half)
                    if lo is not None and hi > 0 and lo < length:
                        zones.append([max(lo, 0.0), min(hi, length), j["id"]])
                zones.sort()
                for a, b in zip(zones, zones[1:]):
                    if b[0] < a[1]:
                        b[0] = a[1]
                stops = [(0.0, "", "")]
                vs = 0.0
                for i in range(1, len(pts) - 1):
                    vs += math.hypot(*_sub(pts[i], pts[i - 1]))
                    if not any(z[0] - 1.0 < vs < z[1] + 1.0 for z in zones):
                        stops.append((vs, "", ""))
                for lo, hi, jid in zones:
                    stops.append((lo, jid, ""))
                    stops.append((hi, "", jid))
                stops.append((length, "", ""))
                stops.sort(key=lambda s: s[0])
                kept = []
                for st in stops:
                    if kept and st[0] - kept[-1][0] < 1.0:
                        kept[-1] = (kept[-1][0], kept[-1][1] or st[1], kept[-1][2] or st[2])
                        continue
                    kept.append(st)
                base = "%s_%s%d" % (c["name"].replace(" ", "").replace("#", "_").lower(), "fb"[di], li)
                ids = []
                for k, (t, jin, jout) in enumerate(kept):
                    nid = "%s_%d" % (base, k)
                    p, d = _at(pts, min(t, length - 0.01) if k < len(kept) - 1 else length - 0.01)
                    if k == len(kept) - 1:
                        p = pts[-1]
                    nodes[nid] = {"pos": r2(p), "dir": [round(d[0], 4), round(d[1], 4)]}
                    if jin:
                        nodes[nid]["junction"] = jin
                    ids.append(nid)
                for a, b in zip(ids, ids[1:]):
                    edges.append({"from": a, "to": b})
                lanes.append({"chain": ci, "ids": ids, "stops": kept})

    # Turns between two streets meeting at a right angle.
    for j in junctions:
        if len({chains[i]["street"] for i in j["chains"]}) != 2:
            continue
        for la in lanes:
            for lb in lanes:
                if la["chain"] not in j["chains"] or lb["chain"] not in j["chains"] or chains[la["chain"]]["street"] == chains[lb["chain"]]["street"]:
                    continue
                ins = [la["ids"][k] for k, st in enumerate(la["stops"]) if st[1] == j["id"]]
                outs = [lb["ids"][k] for k, st in enumerate(lb["stops"]) if st[2] == j["id"]]
                if not ins or not outs:
                    continue
                a, b = nodes[ins[0]], nodes[outs[0]]
                if abs(_dot(a["dir"], b["dir"])) > 0.1:
                    continue
                den = _cross(a["dir"], b["dir"])
                w = _sub(b["pos"], a["pos"])
                ta = _cross(w, b["dir"]) / den
                tb = -_cross(w, a["dir"]) / den
                radius = min(ta, tb, 9.0) - 0.3
                if ta > 0 and tb > 0 and radius >= 3.0:
                    edges.append({"from": ins[0], "to": outs[0], "radius": round(radius, 2)})

    has_in = {e["to"] for e in edges}
    has_out = {e["from"] for e in edges}
    for nid, n in nodes.items():
        if nid not in has_in:
            n["entry"] = True
        if nid not in has_out:
            n["exit"] = True
    edges.sort(key=lambda e: (e["from"], e["to"]))

    # Crosswalks and sidewalk corners where two grid-aligned streets cross.
    crossings, corners = [], []
    for j in junctions:
        cs = [chains[i] for i in sorted(j["chains"])]
        if len({c["street"] for c in cs}) != 2 or len(j["pts"]) != 1:
            continue
        p = j["pts"][0]
        local = []
        for c in cs:
            near = min(range(len(c["pts"]) - 1), key=lambda i: _dist_to_segment(p, c["pts"][i], c["pts"][i + 1]))
            local.append((c, _norm(_sub(c["pts"][near + 1], c["pts"][near]))))
        if not all(abs(d[0]) < 0.03 or abs(d[1]) < 0.03 for _, d in local):
            continue
        for (c, d), (oc, _) in ((local[0], local[1]), (local[1], local[0])):
            along_z = abs(d[0]) < 0.03
            across = p[0] if along_z else p[1]
            for side in (-1, 1):
                q = (p[0], p[1] + side * (oc["width"] / 2 + 2.0)) if along_z else (p[0] + side * (oc["width"] / 2 + 2.0), p[1])
                if min(_dist_to_segment(q, c["pts"][i], c["pts"][i + 1]) for i in range(len(c["pts"]) - 1)) < 1.0:
                    crossings.append({"axis": "x" if along_z else "z", "road": [round(across - c["width"] / 2, 2), round(across + c["width"] / 2, 2)],
                                      "at": round(q[1] if along_z else q[0], 2)})
        wx = next(c for c, d in local if abs(d[0]) < 0.03)["width"] / 2 + 2.0
        wz = next(c for c, d in local if abs(d[1]) < 0.03)["width"] / 2 + 2.0
        for sx in (-1, 1):
            for sz in (-1, 1):
                corners.append(r2((p[0] + sx * wx, p[1] + sz * wz)))
    out_j = [{"id": j["id"], "center": r2(j["center"]), "streets": sorted({chains[i]["street"] for i in j["chains"]})} for j in junctions]
    return {"nodes": nodes, "edges": edges}, out_j, crossings, corners


def places(buildings, roads):
    """A door per building on the side facing its nearest street: homes for
    residential lots, work for offices, food for commercial ground floors."""
    segs = [(s["a"], s["b"]) for r in roads for s in r["segments"]]
    out = {}
    for b in buildings:
        if "_" in b["id"] or b["landuse"] == 0:
            continue
        ring = b["footprint"]
        best = None
        for i in range(len(ring)):
            p0, p1 = ring[i - 1], ring[i]
            m = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
            if math.hypot(p1[0] - p0[0], p1[1] - p0[1]) < 3.0:
                continue
            for a, c in segs:
                d = _dist_to_segment(m, a, c)
                if best is None or d < best[0]:
                    best = (d, p0, p1)
        if best is None:
            continue
        _, p0, p1 = best
        e = _norm((p1[0] - p0[0], p1[1] - p0[1]))
        n = (-e[1], e[0])
        m = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
        if contains(ring, (m[0] + n[0] * 0.3, m[1] + n[1] * 0.3)):
            n = (-n[0], -n[1])
        pos = r2((m[0] + n[0] * 0.6, m[1] + n[1] * 0.6))
        kind = "home" if b["landuse"] in (1, 2, 3, 4) else "work"
        out["%s_%s" % (kind, b["id"])] = {"pos": pos, "inside": True}
        if b["landuse"] in (4, 5):
            out["food_%s" % b["id"]] = {"pos": pos, "inside": False, "food": True}
    return out


def _dist_to_segment(p, a, b):
    ab = (b[0] - a[0], b[1] - a[1])
    l2 = ab[0] ** 2 + ab[1] ** 2
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / l2))
    return math.hypot(p[0] - a[0] - ab[0] * t, p[1] - a[1] - ab[1] * t)


if __name__ == "__main__":
    BOX.update(AREAS[sys.argv[3] if len(sys.argv) > 3 else "flatiron"])
    fetch(sys.argv[1])
    convert(sys.argv[1], sys.argv[2])
