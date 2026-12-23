#!/usr/bin/env python3
"""Check trainer pictures (Decision 157): each trainer's battle portrait and street figure.

  python3 tools/art_pipeline/check_trainers.py <trainers.json> <pictures folder> [id ...]

For each row of trainers.json it reads <id>_battle.png and <id>_street.png and prints one line per picture: OK, or every
rule it breaks. Exit code 0 only when every picture passes. It reads pictures and changes nothing. Standard library only.
"""
from __future__ import annotations

import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import art_lib as al  # noqa: E402

EYE = (33, 24, 33)
MAX_COLOURS = 15
STREET_SIZE = (48, 32)
SIDES = ("front", "back", "side")


def light(c) -> float:
    return al.luma(c) * 255.0


def lab(c):
    v = [((x / 255) / 12.92 if x <= 10 else (((x / 255) + .055) / 1.055) ** 2.4) for x in c]
    x = (v[0] * .4124 + v[1] * .3576 + v[2] * .1805) / .9505
    y = v[0] * .2126 + v[1] * .7152 + v[2] * .0722
    z = (v[0] * .0193 + v[1] * .1192 + v[2] * .9505) / 1.089

    def f(t):
        return t ** (1 / 3) if t > .008856 else 7.787 * t + 16 / 116
    return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))


def share_of(pix, target, tint=.94, strength=.60, near=20, grey_near=32) -> float:
    """The share of pixels that read as the target colour: the same tint, about as strong, and about as light.
    A grey cloth is drawn in steps from light to dark, so a grey target takes a wider range of lightness."""
    t = lab(target)
    tc = math.hypot(t[1], t[2])
    memo, n = {}, 0
    for c in pix:
        if c not in memo:
            q = lab(c)
            qc = math.hypot(q[1], q[2])
            if tc < 12:                        # a grey, black or white
                memo[c] = qc < 12 and abs(q[0] - t[0]) < grey_near
            else:
                memo[c] = qc > strength * tc and (q[1] * t[1] + q[2] * t[2]) / (qc * tc) > tint and abs(q[0] - t[0]) < near
        n += memo[c]
    return n / max(1, len(pix))


def is_skin(c, target) -> bool:
    """True for the skin's own tint at any strength of light, dark lines left out."""
    t, q = lab(target), lab(c)
    tc, qc = math.hypot(t[1], t[2]), math.hypot(q[1], q[2])
    turn = abs((math.atan2(q[2], q[1]) - math.atan2(t[2], t[1]) + math.pi) % (2 * math.pi) - math.pi)
    return q[0] >= 26 and .45 * tc <= qc <= 1.8 * tc and math.degrees(turn) <= 25


def skin_of(pix, target):
    """Head pixels of the skin's own tint: their share, and how light the middle one is."""
    lights = sorted(lab(c)[0] for c in pix if is_skin(c, target))
    return len(lights) / max(1, len(pix)), (lights[len(lights) // 2] if lights else 0.0)


def marks_in_skin(f, target) -> int:
    """Dark pixels on the head with skin within three pixels on both sides: eyes or a mouth."""
    n = 0
    for y in range(10, 22):
        for x in range(1, 15):
            if f.alpha(x, y) and light(f.rgb(x, y)) < 48:
                sides = [[f.rgb(k, y) for k in ks if f.alpha(k, y)] for ks in (range(max(0, x - 3), x), range(x + 1, min(16, x + 4)))]
                n += all(any(is_skin(c, target) for c in part) for part in sides)
    return n


def figure(im):
    """The box (x0, y0, x1, y1) around everything drawn, and the drawn pixels' colours; box is None when nothing is."""
    pts = [(x, y) for y in range(im.h) for x in range(im.w) if im.alpha(x, y)]
    if not pts:
        return None, []
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return (min(xs), min(ys), max(xs) + 1, max(ys) + 1), [im.rgb(x, y) for x, y in pts]


def common(im, label):
    bad = []
    if any(im.alpha(x, y) not in (0, 255) for y in range(im.h) for x in range(im.w)):
        bad.append(f"{label}: half-see-through pixels")
    _, pix = figure(im)
    cols = set(pix)
    if len(cols) > MAX_COLOURS:
        bad.append(f"{label}: {len(cols)} colours, at most {MAX_COLOURS}")
    if any(al.to_gba(c) != c for c in cols):
        bad.append(f"{label}: a colour that isn't 15-bit")
    if any(r > 150 and b > 150 and g < 100 and abs(r - b) < 80 for r, g, b in cols):
        bad.append(f"{label}: magenta left over from the background")
    dark = sum(1 for c in pix if light(c) < 22 and c != EYE)
    if dark > .02 * len(pix):
        bad.append(f"{label}: {dark} near-black pixels (Decision 41: a line is a dark shade of its own colour)")
    return bad


def colours(im, row, label):
    """The crew's main and second colours over the whole figure, and the person's own skin in the head."""
    battle = label == "battle"
    box, pix = figure(im)
    top = round((box[3] - box[1]) * (.36 if battle else .5))
    _, head = figure(im.crop(box[0], box[1], box[2], box[1] + top))
    bad = []
    for name, want in (("main", .15), ("mark", .025 if battle else .05)):
        got = share_of(pix, al.hexc(row[name]))
        if got < want:
            bad.append(f"{label}: the {name} colour {row[name]} covers {got:.3f}, want {want}")
    got, middle = skin_of(head, al.hexc(row["skin"]))
    want, target = (.04 if battle else .15), lab(al.hexc(row["skin"]))[0]
    if got < want or abs(middle - target) > 15:
        bad.append(f"{label}: skin covers {got:.2f} of the head at lightness {middle:.0f}, want {want} at {target:.0f} give or take 15")
    return bad


def check_battle(im, row, size=64):
    if (im.w, im.h) != (size, size):
        return [f"battle: {im.w}x{im.h}, want {size}x{size}"]
    bad = common(im, "battle")
    box, pix = figure(im)
    if box is None:
        return ["battle: empty"]
    tall, wide, share = box[3] - box[1], box[2] - box[0], len(pix) / (size * size)
    if box[3] != size - 1:
        bad.append(f"battle: the feet end on row {box[3] - 1}, want {size - 2}")
    if not .84 * size <= tall <= .97 * size:
        bad.append(f"battle: {tall} rows tall")
    if not .34 * size <= wide <= .97 * size:
        bad.append(f"battle: {wide} columns wide")
    if not .20 <= share <= .62:
        bad.append(f"battle: fills {share:.2f} of the picture, want 0.20 to 0.62")
    return bad + colours(im, row, "battle")


def check_street(im, row):
    if (im.w, im.h) != STREET_SIZE:
        return [f"street: {im.w}x{im.h}, want 48x32"]
    bad = common(im, "street")
    for n, side in enumerate(SIDES):
        f = im.crop(16 * n, 0, 16 * n + 16, 32)
        box, _ = figure(f)
        if box is None:
            bad.append(f"street {side}: empty")
            continue
        w, h = box[2] - box[0], box[3] - box[1]
        if box[3] != 31:
            bad.append(f"street {side}: the feet end on row {box[3] - 1}, want 30")
        if not 18 <= h <= 22:
            bad.append(f"street {side}: {h} rows tall, want 18 to 22")
        if not 11 <= w <= 16:
            bad.append(f"street {side}: {w} columns wide, want 11 to 16")
        if side == "front":
            eyes = [x for y in range(12, 20) for x in range(3, 13)
                    if f.alpha(x, y) and light(f.rgb(x, y)) < 48 and f.alpha(x - 1, y) and f.alpha(x + 1, y)]
            if not any(x <= 7 for x in eyes) or not any(x >= 8 for x in eyes):
                bad.append("street front: no pair of dark eyes")
            bad += colours(f, row, "street")
        if side == "back" and marks_in_skin(f, al.hexc(row["skin"])):
            bad.append("street back: a face on the back of the head")
        if side == "side":
            head = [(x, f.rgb(x, y)) for y in range(10, 21) for x in range(16) if f.alpha(x, y)]
            face = [x for x, c in head if is_skin(c, al.hexc(row["skin"]))]
            if head and face and sum(face) / len(face) > sum(x for x, _ in head) / len(head) + .5:
                bad.append("street side: it faces right; convert it again with --mirror-side")
    return bad


def main(argv) -> int:
    if len(argv) < 2:
        print(__doc__)
        return 2
    with open(argv[0], encoding="utf-8") as f:
        doc = json.load(f)
    folder, only, fails = argv[1], set(argv[2:]), 0
    size = int(doc.get("battle_size", 64))
    for row in doc["trainers"]:
        if only and row["id"] not in only:
            continue
        for kind in ("battle", "street"):
            name = f"{row['id']}_{kind}.png"
            p = os.path.join(folder, name)
            if not os.path.exists(p):
                print(f"MISSING {name}")
                fails += 1
                continue
            im = al.read_png(p)
            bad = check_battle(im, row, size) if kind == "battle" else check_street(im, row)
            fails += bool(bad)
            print(f"{'FAIL' if bad else 'OK  '} {name}" + "".join("\n       " + b for b in bad))
    print(f"[TRAINERS {'FAIL' if fails else 'OK'}] {fails} picture(s) to redo")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
