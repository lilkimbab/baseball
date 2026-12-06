"""Lays out the frames game_film saved (game/tools/game_film.gd), by scene: contact sheets of
cols x 4 frames, each labelled with its scene, frame and what it shows (a play's result, a
broadcast moment, the walk to first ...), so a whole game can be looked through scene by scene.

    python3 tools/film_sheets.py <film log> <frames prefix> <out dir> [kinds,comma] [cols] [thumb width]

    <film log>       the game's printed output (the "film: ..." lines)
    <frames prefix>  the --out given to game_film (its frames are <prefix>_<scene>_<frame>.png)
    kinds            only these scenes (e.g. home_run,replay,pitcher_change); all when left out
"""
import collections
import os
import re
import sys

from PIL import Image, ImageDraw

ROWS = 4


def main():
    log, prefix, out = sys.argv[1], sys.argv[2], sys.argv[3]
    only = sys.argv[4].split(",") if len(sys.argv) > 4 and sys.argv[4] else None
    cols = int(sys.argv[5]) if len(sys.argv) > 5 else 5
    tw = int(sys.argv[6]) if len(sys.argv) > 6 else 512
    th = tw * 9 // 16
    os.makedirs(out, exist_ok=True)
    frames = []
    for line in open(log, errors="ignore"):
        m = re.match(r"film: (\d+)_(\d+) \| (\w+) \| (.*)", line)
        if m:
            frames.append((int(m.group(1)), int(m.group(2)), m.group(3), m.group(4).strip()))
    by_scene = collections.OrderedDict()
    for f in frames:
        by_scene.setdefault(f[0], []).append(f)
    summary = collections.Counter()
    sheet = []
    count = 0

    def flush():
        nonlocal sheet, count
        if not sheet:
            return
        img = Image.new("RGB", (tw * cols, th * ((len(sheet) + cols - 1) // cols)), "black")
        d = ImageDraw.Draw(img)
        for k, (f, path) in enumerate(sheet):
            x, y = (k % cols) * tw, (k // cols) * th
            if os.path.exists(path):
                img.paste(Image.open(path).convert("RGB").resize((tw, th)), (x, y))
            d.rectangle([x, y, x + 150, y + 13], fill="black")
            d.text((x + 3, y + 1), "%03d_%03d %s" % (f[0], f[1], f[2]), fill="yellow")
        name = "%s/sheet_%03d.png" % (out, count)
        img.save(name)
        print(name, len(sheet), "frames", "scenes %d-%d" % (sheet[0][0][0], sheet[-1][0][0]))
        sheet = []
        count += 1

    for fs in by_scene.values():
        kind = fs[0][2]
        summary[kind] += 1
        if only and kind not in only:
            continue
        for f in fs:
            sheet.append((f, "%s_%03d_%03d.png" % (prefix, f[0], f[1])))
            if len(sheet) >= cols * ROWS:
                flush()
    flush()
    print(dict(summary))


main()
