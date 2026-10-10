# NYC import sources

`tools/import_nyc/build.sh` builds `assets/nyc/flatiron.json` (the prototype box) and `assets/nyc/madison_square.json` (the full default area) from the datasets below. All are NYC Open Data, published by the City of New York. Their API metadata names no license (the `license` field is empty), so the portal's terms of use govern (https://opendata.cityofnewyork.us/overview/#termsofuse); confirm them before shipping. No account or API key is needed. The importer queries the unauthenticated Socrata API with a bounding box (40.7365 to 40.7470 N, 73.9810 to 73.9955 W) and caches each response once in `$NYC_CACHE`. Fetched 2026-10-10.

| Data | Dataset | API endpoint | Used for |
| --- | --- | --- | --- |
| Building footprints | BUILDING, `5zhs-2jue` (DoITT, updated 2026-10-05) | https://data.cityofnewyork.us/resource/5zhs-2jue.json | Footprint polygons, `height_roof` (ft), `construction_year`, `name`, BIN |
| Street centerline | Centerline (CSCL), `inkn-q76z` (DoITT, updated 2026-10-05) | https://data.cityofnewyork.us/resource/inkn-q76z.json | Street lines, `trafdir` (FT, TF, TW), `streetwidth` (ft), `number_travel_lanes` |
| Sidewalks | NYC Planimetric Database: Sidewalk, `52n9-sdep` | https://data.cityofnewyork.us/resource/52n9-sdep.json | Curb rings (outer ring) and lots or lawns (inner rings) |
| Tax lots | PLUTO, `64uk-42ks` (DCP, updated 2026-08-24) | https://data.cityofnewyork.us/resource/64uk-42ks.json | `numfloors`, `landuse`, `bldgclass` joined by BBL |
| Street trees | 2015 Street Tree Census, `uvpi-gqnh` | https://data.cityofnewyork.us/resource/uvpi-gqnh.json | Live tree positions |

## Not used, and why

- **LION** (`2v4z-66xt`, DCP). It ships only as a file geodatabase or shapefile zip, which needs GDAL to read; the importer is stdlib Python. CSCL carries the same per-segment traffic direction (`trafdir`), and the tests check one-way directions against CSCL.
- **NYC 3D Building Model** (`tnru-abg2`, `u5j4-zxpn`). Multipatch and CityGML by community district, hundreds of MB, no stdlib reader. Roofs are flat extrusions to `height_roof` instead.
- **Planimetric curbs** (`5xvt-8cbk`). The outer ring of each sidewalk polygon is the curb line, so the curb layer adds nothing for this box.
- **OpenStreetMap**. Not used, so no ODbL obligations apply.

## Frame

- Origin: the centroid of the Madison Square Park curb ring (40.7422038 N, 73.9879681 W, written to `frame` in the output).
- Axes: the Manhattan street grid. The grid bearing is measured from the 5th Ave and Madison Ave centerlines (length-weighted, 29.00 degrees east of true north). +X is grid east, +Z is grid south (downtown), +Y is up.
- Projection: WGS84 to a local tangent plane at the origin (ellipsoidal radii of curvature), then rotated onto the grid. Error stays under 5 cm across the box.
- Heights: `height_roof` is above ground. `ground_elevation` is kept in the data, but the level is flat.

## Fiction

Building names in the data are the city's own (for example "Flatiron Building"). The game shows no business names yet. When it does, they must be fictional names in the real locations.
