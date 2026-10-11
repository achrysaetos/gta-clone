"""Cuts the demo reel recorded by record.sh and encodes the mp4 and the GIF.

    python3 tools/tour/edit.py OUT_DIR [--crf N] [--reuse] [--gif START:END,START:END,...]

Each model wait keeps its first HEAD and last TAIL seconds; the middle is cut,
so the on-screen real-time counter jumps and the viewer sees how long it took.
GIF ranges are in seconds of the edited video. --reuse keeps an mp4 already
encoded. Writes OUT_DIR/faultline_demo.mp4,
OUT_DIR/faultline_demo.gif and prints each segment's edited timestamp.
"""
import argparse
import json
import os
import subprocess

HEAD = 1.5
TAIL = 0.6
MP4_MAX = 30 * 1024 * 1024
GIF_MAX = 8 * 1000 * 1000


def cuts(marks):
    fps = marks["fps"]
    out = []
    for w in marks["waits"]:
        if "end" not in w:
            continue
        a, b = w["start"] + int(HEAD * fps), w["end"] - int(TAIL * fps)
        if b - a > fps // 2:
            out.append((a, b))
    return out


def edited_time(frame, cut_list, fps):
    removed = sum(min(b, frame) - a for a, b in cut_list if frame > a)
    return (frame - removed) / fps


def encode(src, dst, cut_list, fps, crf):
    keep = "+".join(f"between(n,{a},{b})" for a, b in cut_list) or "0"
    akeep = "+".join(f"between(t,{a / fps:.4f},{b / fps:.4f})" for a, b in cut_list) or "0"
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-i", src,
        "-vf", f"select='not({keep})',setpts=N/{fps}/TB,scale=1280:720:flags=lanczos",
        "-af", f"aselect='not({akeep})',asetpts=N/SR/TB",
        "-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-pix_fmt", "yuv420p",
        "-r", str(fps), "-movflags", "+faststart", "-c:a", "aac", "-b:a", "96k", dst,
    ], check=True)


def gif(src, dst, ranges, fps=10, width=640):
    parts = []
    for i, r in enumerate(ranges):
        a, b = (float(x) for x in r.split(":"))
        parts.append(f"[0:v]trim={a}:{b},setpts=PTS-STARTPTS,fps={fps},scale={width}:-1:flags=lanczos[p{i}]")
    joined = "".join(f"[p{i}]" for i in range(len(ranges)))
    graph = ";".join(parts) + f";{joined}concat=n={len(ranges)}:v=1:a=0,split[x][y];[x]palettegen=max_colors=96:stats_mode=diff[pal];[y][pal]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-filter_complex", graph, "-loop", "0", dst], check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--crf", type=int, default=24)
    ap.add_argument("--gif", default="")
    ap.add_argument("--reuse", action="store_true")
    args = ap.parse_args()
    marks = json.load(open(os.path.join(args.out, "shots", "demo.json")))
    fps = marks["fps"]
    cut_list = cuts(marks)
    mp4 = os.path.join(args.out, "faultline_demo.mp4")
    crf = args.crf
    if not (args.reuse and os.path.exists(mp4)):
        encode(os.path.join(args.out, "raw.avi"), mp4, cut_list, fps, crf)
    while os.path.getsize(mp4) > MP4_MAX:
        crf += 2
        encode(os.path.join(args.out, "raw.avi"), mp4, cut_list, fps, crf)
    print(f"mp4 crf {crf}, {os.path.getsize(mp4) / 1e6:.1f} MB, {edited_time(marks['end'], cut_list, fps):.1f} s")
    for w in marks["waits"]:
        print(f"  wait {w['what']}: {w.get('real_s', 0):.1f} s real")
    for s in marks["segments"]:
        t = edited_time(s["frame"], cut_list, fps)
        print(f"  {int(t // 60)}:{t % 60:04.1f}  {s['title']}")
    if args.gif:
        out = os.path.join(args.out, "faultline_demo.gif")
        gif(mp4, out, args.gif.split(","))
        size = os.path.getsize(out)
        print(f"gif {size / 1e6:.1f} MB" + ("  OVER 8 MB" if size > GIF_MAX else ""))


main()
