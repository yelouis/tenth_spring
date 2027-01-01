#!/usr/bin/env python3
"""tools/art_pipeline/draw_street_wear.py — draws the broken pavement (Decision 188, Item 274).

    python3 -I tools/art_pipeline/draw_street_wear.py            draws the sheet and writes its pieces into the list
    python3 -I tools/art_pipeline/draw_street_wear.py --check    draws it again in memory and fails if the repository's copy differs

Cracks, slabs worked loose, potholes and the grass that has come up through all of it. Image models drew cracks and tufts as tiles, houses and
specks in three runs, so the human chose to have them drawn by code (Decision 38); these are their bigger family. Everything here is this
project's own work: no picture of any game is read.

The sheet, game/assets/original/terrain/street_wear.png, is 16 tiles wide. Its upper half is drawn as it is. Its lower half says where the game
lets its own lawn grow, so a patch of grass in a street and the park beside it are the same grass, whichever tiles the map is drawn with.
The list, game/config/street_wear.json, holds the pieces (written here) and how much of them a place gets (set by hand, left alone here).
Each piece keeps its own seed, so drawing the sheet twice gives the same bytes."""
import json, math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import art_lib as al  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
SHEET = os.path.join(ROOT, "game", "assets", "original", "terrain", "street_wear.png")
LIST = os.path.join(ROOT, "game", "config", "street_wear.json")
WIDE = 16
T = 16
DARK, MID, LITE = (92, 90, 118), (150, 148, 172), (250, 249, 244)          # a crack: its bottom, its shoulder, the lit edge
G1, G2, G3, G4 = (140, 216, 160), (106, 192, 130), (66, 154, 100), (36, 108, 80)
G25 = (90, 176, 116)   # grass, light to dark
D1, D2, D3 = (190, 156, 112), (160, 124, 84), (126, 94, 66)                 # bare earth
D4 = (92, 68, 56)
YEL, WHT = (248, 220, 88), (250, 250, 240)

LAWN = "lawn"                                                               # filled by the game with its own lawn, so a patch and the park beside it match

class Pic:
    def __init__(s, w, h): s.w, s.h, s.p = w * T, h * T, {}
    def put(s, x, y, c):
        if 0 <= x < s.w and 0 <= y < s.h: s.p[(x, y)] = c
    def get(s, x, y): return s.p.get((x, y))
    def image(s, lawn=False):
        im = al.Image(s.w, s.h)
        for (x, y), c in s.p.items():
            if (c == LAWN) == lawn: im.set(x, y, (255, 255, 255, 255) if lawn else c + (255,))
        return im

def noise(rng, step, w, h):
    gx, gy = w // step + 3, h // step + 3; g = [[rng.random() for _ in range(gx)] for _ in range(gy)]
    def f(x, y):
        x /= step; y /= step; i, j = int(x), int(y); a, b = x - i, y - j; a = a * a * (3 - 2 * a); b = b * b * (3 - 2 * b)
        return (g[j][i] * (1 - a) + g[j][i + 1] * a) * (1 - b) + (g[j + 1][i] * (1 - a) + g[j + 1][i + 1] * a) * b
    return f

def crack(pic, rng, a, b, wob=2.4, wide=0.35, tufts=0.0):
    """One jagged crack from a to b; returns its pixels."""
    n = max(2, int(math.dist(a, b) / 5)); pts = [a]; dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy) or 1
    for i in range(1, n):
        t = i / n; o = rng.uniform(-wob, wob); pts.append((a[0] + dx * t - dy / L * o, a[1] + dy * t + dx / L * o))
    pts.append(b); line = []
    for p, q in zip(pts, pts[1:]):
        k = max(abs(q[0] - p[0]), abs(q[1] - p[1]), 1)
        for i in range(int(k) + 1): line.append((round(p[0] + (q[0] - p[0]) * i / k), round(p[1] + (q[1] - p[1]) * i / k)))
    line = list(dict.fromkeys(line)); steep = abs(dy) > abs(dx)
    for i, (x, y) in enumerate(line):
        edge = min(i, len(line) - 1 - i)
        sx, sy = (1, 0) if steep else (0, 1)
        if pic.get(x + sx, y + sy) is None: pic.put(x + sx, y + sy, LITE)
        if edge > 4 and rng.random() < wide: pic.put(x - sx, y - sy, MID)
        pic.put(x, y, DARK if edge > 1 else MID)
    if tufts:
        i = rng.randint(2, 6)
        while i < len(line) - 2:
            if rng.random() < tufts: tuft(pic, rng, *line[i], rng.choice([2, 3, 3, 4]))
            i += rng.randint(5, 9)
    return line

def tuft(pic, rng, x, y, size=3):
    """A few blades standing in a crack: small, flat and low."""
    for b in range(size + 1):
        bx = x - size // 2 + b; hgt = rng.randint(2, 2 + size // 2 + (1 if abs(b - size / 2) < 1 else 0)); lean = (-1 if b < size / 2 else 1) if rng.random() < .5 else 0
        for k in range(hgt): pic.put(bx + (lean if k == hgt - 1 else 0), y - k, G1 if k == hgt - 1 else (G2 if k else G3))
    for b in range(size + 1): pic.put(x - size // 2 + b, y + 1, G4)

def blob(rng, w, h, m, step=7, rough=.42):
    """A ragged patch that keeps clear of its picture's edge."""
    for _ in range(200):
        b = blob_once(rng, w, h, m, step, rough)
        if b and all(2 <= x < w - 2 and 3 <= y < h - 2 for x, y in b) and len(b) > .34 * w * h: return b
    raise SystemExit("no patch fits %dx%d" % (w, h))

def blob_once(rng, w, h, m, step, rough):
    f, g = noise(rng, step, w, h), noise(rng, 3, w, h); cx, cy = (w - 1) / 2, (h - 1) / 2; out = set()
    for y in range(h):
        for x in range(w):
            d = math.hypot((x - cx) / (cx - m), (y - cy) / (cy - m))
            if d + (f(x, y) - .5) * rough * 2 + (g(x, y) - .5) * rough * .5 < .86: out.add((x, y))
    # one piece only
    best = set(); todo = set(out)
    while todo:
        s = [todo.pop()]; comp = set(s)
        while s:
            x, y = s.pop()
            for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if q in todo: todo.discard(q); comp.add(q); s.append(q)
        if len(comp) > len(best): best = comp
    return best

def mat(pic, rng, cells, keep_stones=0, flowers=0):
    """Short grass over the cells: ragged blades round its edge, small tufts inside, the street showing through in places."""
    cells = set(cells); stones = []
    for _ in range(60):
        if len(stones) >= keep_stones: break
        x, y = rng.choice(sorted(cells)); sw, sh = rng.randint(5, 8), rng.randint(4, 6); box = {(x + i, y + j) for i in range(sw) for j in range(sh)}
        cut = rng.choice(["tl", "tr", "bl", "br"]); cc = rng.randint(1, 3)
        box -= {(x + (i if "l" in cut else sw - 1 - i), y + (j if "t" in cut else sh - 1 - j)) for i in range(cc) for j in range(cc - i)}
        grown = {(a + i, b + j) for a, b in box for i in (-2, 0, 2) for j in (-2, 0, 2)}
        if len(box & cells) >= len(box) * .8 and not any(grown & s for s in stones): stones.append(box)
    for s in stones: cells -= s
    inside = lambda x, y: (x, y) in cells
    for x, y in sorted(cells): pic.put(x, y, LAWN)
    for x, y in sorted(cells):
        if not inside(x, y + 1): pic.put(x, y, G3 if rng.random() < .7 else G4)        # the lower lip lies in shade
        elif not inside(x + 1, y) and rng.random() < .6: pic.put(x, y, G3)
    out = {q for s in stones for q in s}
    for x, y in sorted(cells):                                                        # blades reach out over the street all round
        if not inside(x, y - 1) and (x, y - 1) not in out and rng.random() < .5:
            k = rng.randint(1, 3)
            for j in range(1, k + 1): pic.put(x, y - j, G2 if j < k else G1)
            pic.put(x, y, G3)
        if not inside(x, y + 1) and rng.random() < .4: pic.put(x, y + 1, G3)
        if not inside(x - 1, y) and rng.random() < .25: pic.put(x - 1, y, G2)
    for _ in range(max(1, len(cells) // 150)):                                        # longer tufts inside
        x, y = rng.choice(sorted(cells))
        if all(inside(x + i, y + j) for i in range(-3, 4) for j in range(-4, 3)): tuft(pic, rng, x, y, rng.choice([3, 4]))
    for s in stones:                                                                  # a piece of street left standing in the grass
        for x, y in s:
            if (x, y - 1) not in s: pic.put(x, y, LITE)
            if (x, y + 1) not in s: pic.put(x, y, MID); pic.put(x, y + 1, G4)
            elif (x + 1, y) not in s: pic.put(x, y, MID)
    spots = [c for c in sorted(cells) if all(inside(c[0] + i, c[1] + j) for i in range(-2, 3) for j in range(-2, 3))]
    for _ in range(flowers):
        if not spots: break
        x, y = rng.choice(spots); c = rng.choice([YEL, YEL, WHT]); pic.put(x, y, c); pic.put(x + 1, y, c); pic.put(x, y + 1, G4)
        spots = [q for q in spots if math.dist(q, (x, y)) > 6]

def broken_patch(rng, w, h, m):
    """A patch with straight broken sides, as paving stones leave when they go."""
    cx, cy = w / 2, h / 2; n = rng.randint(7, 10); pts = []
    for i in range(n):
        t = 2 * math.pi * (i + rng.uniform(-.28, .28)) / n; k = rng.uniform(.62, 1.0)
        pts.append((cx + math.cos(t) * (cx - m) * k, cy + math.sin(t) * (cy - m) * k))
    out = set()
    for y in range(h):
        for x in range(w):
            c = False; j = n - 1
            for i in range(n):
                (xi, yi), (xj, yj) = pts[i], pts[j]
                if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi: c = not c
                j = i
            if c: out.add((x, y))
    return out, pts

def hole(pic, rng, m, grass=.5):
    """The paving gone and the earth showing, sunk below the street: shade falls in from the upper left, light catches the lower rim, cracks run off."""
    cells, pts = broken_patch(rng, pic.w, pic.h, m); inside = lambda x, y: (x, y) in cells
    for p in rng.sample(pts, 4):
        v = (p[0] - pic.w / 2, p[1] - pic.h / 2); L = math.hypot(*v) or 1; r = rng.randint(5, 9)
        crack(pic, rng, p, (p[0] + v[0] / L * r, p[1] + v[1] / L * r), 1.4, 0)
    f = noise(rng, 6, pic.w, pic.h)
    for x, y in sorted(cells): pic.put(x, y, D1 if f(x, y) > .6 else D2)
    for x, y in sorted(cells):
        if not inside(x, y - 1) or not inside(x - 1, y): pic.put(x, y, DARK)
        elif not inside(x, y - 2) or not inside(x - 2, y) or not inside(x - 1, y - 1): pic.put(x, y, D4)
        elif not inside(x, y - 3) or not inside(x - 3, y): pic.put(x, y, D3)
    for x, y in sorted(cells):
        for q in ((x, y + 1), (x + 1, y)):
            if q not in cells: pic.put(*q, LITE)
    for _ in range(len(cells) // 60):                                                  # bits of paving lying in it
        x, y = rng.choice(sorted(cells))
        if all(inside(x + i, y + j) for i in range(-3, 5) for j in range(-3, 4)):
            for i in range(3): pic.put(x + i, y, LITE); pic.put(x + i, y + 1, MID); pic.put(x + i, y + 2, D4)
    low = [c for c in sorted(cells) if not inside(c[0], c[1] + 1)]
    i = rng.randint(1, 5)
    while i < len(low):
        if rng.random() < grass: tuft(pic, rng, low[i][0], low[i][1] - rng.randint(0, 2), rng.choice([3, 4, 5]))
        i += rng.randint(4, 8)

def slabs(pic, rng, n, m, grass=.4, sunk=1):
    """Paving broken into plates: a net of cracks with lit edges, a plate or two gone, grass in the gaps."""
    w, h = pic.w, pic.h; area = blob_once(rng, w, h, m, 9, .3); pts = []; far = math.sqrt(w * h / n) * .72
    for _ in range(6000):
        p = (rng.uniform(m, w - m), rng.uniform(m, h - m))
        if all(math.dist(p, q) > far for q in pts): pts.append(p)
    f, g = noise(rng, 6, w, h), noise(rng, 6, w, h); own = {}
    for x, y in sorted(area):
        a, b = x + (f(x, y) - .5) * 4, y + (g(x, y) - .5) * 4
        own[(x, y)] = min(range(len(pts)), key=lambda i: math.dist((a, b), pts[i]))
    mid = sorted({own[c] for c in area if abs(c[0] - w / 2) < w * .28 and abs(c[1] - h / 2) < h * .28}); low = set(rng.sample(mid, min(sunk, len(mid))))
    gap = {c for c, o in own.items() if any(own.get(q, o) != o for q in ((c[0] + 1, c[1]), (c[0], c[1] + 1)))}
    for x, y in sorted(area):
        o = own[(x, y)]
        if (x, y) in gap: pic.put(x, y, DARK); continue
        if o in low: pic.put(x, y, D2 if f(x, y) < .6 else D1)
        if (x, y - 1) in gap or (x - 1, y) in gap: pic.put(x, y, D4 if o in low else LITE)
        elif o not in low and (x, y + 1) in gap and rng.random() < .5: pic.put(x, y, MID)
    for x, y in sorted(area):                                                                  # where a missing plate meets sound street
        if own[(x, y)] in low and any(q not in area for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))): pic.put(x, y, DARK)
    g2 = sorted(gap); i = rng.randint(0, 6)
    while i < len(g2):
        if rng.random() < grass: tuft(pic, rng, *g2[i], rng.choice([2, 3, 3, 4]))
        i += rng.randint(10, 18)

def make():
    P = []
    def add(kind, name, w, h, fn, seed):
        rng = random.Random(seed); pic = Pic(w, h); fn(pic, rng); P.append((kind, name, w, h, pic.image(), pic.image(True)))
    for i, s in enumerate([3, 8, 21, 34, 55, 71]):                                    # one tile: a short crack, or a tuft in one
        add("crack", f"crack_{i}", 1, 1, lambda p, r: (crack(p, r, (1, r.randint(3, 12)), (14, r.randint(3, 12)), 3, .3, 0), crack(p, r, (r.randint(5, 9), 7), (r.randint(3, 12), 14), 1.5, 0)) if r.random() < .7 else crack(p, r, (r.randint(3, 6), 1), (r.randint(8, 13), 14), 3, .3), s)
    for i, s in enumerate([4, 9, 14, 23, 31, 47]):
        add("tuft", f"tuft_{i}", 1, 1, lambda p, r: [tuft(p, r, r.randint(3, 12), r.randint(5, 13), r.choice([2, 3, 4])) for _ in range(r.randint(2, 3))], s)
    for i, s in enumerate([5, 12, 27]):
        add("seam", f"seam_h_{i}", 4, 1, lambda p, r: (crack(p, r, (1, r.randint(4, 11)), (62, r.randint(4, 11)), 3.5, .4, .75), crack(p, r, (r.randint(15, 25), 8), (r.randint(12, 30), 14), 1.5, 0), crack(p, r, (r.randint(38, 50), 7), (r.randint(36, 54), 2), 1.5, 0)), s)
    for i, s in enumerate([6, 17, 33]):
        add("seam", f"seam_v_{i}", 1, 4, lambda p, r: (crack(p, r, (r.randint(5, 10), 1), (r.randint(5, 10), 62), 3.5, .4, .75), crack(p, r, (8, r.randint(15, 25)), (14, r.randint(12, 30)), 1.5, 0), crack(p, r, (7, r.randint(38, 50)), (2, r.randint(36, 54)), 1.5, 0)), s)
    for i, s in enumerate([7, 19, 28]):
        add("seam", f"seam_d_{i}", 3, 3, lambda p, r: (crack(p, r, (2, r.randint(2, 10)), (45, r.randint(36, 45)), 5, .45, .7), crack(p, r, (r.randint(18, 26), 22), (r.randint(26, 40), 4), 3, .2, .5), crack(p, r, (r.randint(20, 28), 28), (r.randint(4, 16), 43), 3, .2, .5)), s)
    for i, s in enumerate([2, 11, 25]):
        add("slabs", f"slabs_s_{i}", 2, 2, lambda p, r, i=i: slabs(p, r, 9, 1, .5, 0 if i == 0 else 1), s)
    for i, s in enumerate([13, 29, 41]):
        add("slabs", f"slabs_m_{i}", 3, 2, lambda p, r: slabs(p, r, 14, 1, .5, 1), s)
    for i, s in enumerate([53, 77]): add("slabs", f"slabs_l_{i}", 4, 3, lambda p, r: slabs(p, r, 28, 2, .5, 3), s)
    for i, s in enumerate([15, 37, 58]):
        add("hole", f"hole_s_{i}", 2, 2, lambda p, r: hole(p, r, 6), s)
    for i, s in enumerate([16, 39, 64]):
        add("hole", f"hole_m_{i}", 3, 2, lambda p, r: hole(p, r, 6), s)
    for i, s in enumerate([18, 43, 61]):
        add("grass", f"grass_s_{i}", 2, 2, lambda p, r: mat(p, r, blob(r, 32, 32, 4, 6, .5), 0, r.randint(0, 2)), s)
    for i, s in enumerate([20, 45, 63]):
        add("grass", f"grass_m_{i}", 3, 2, lambda p, r: mat(p, r, blob(r, 48, 32, 4, 7, .55), 1, 2), s)
    for i, s in enumerate([22, 48]):
        add("grass", f"grass_l_{i}", 4, 3, lambda p, r: mat(p, r, blob(r, 64, 48, 4, 8, .6), 2, 4), s)
    def verge(p, r):
        x = r.randint(1, 4)
        while x < p.w - 3:
            tuft(p, r, x, r.randint(3, 6), r.choice([2, 3, 4, 5]))
            if r.random() < .4: tuft(p, r, x + r.randint(-1, 2), r.randint(8, 11), 2)
            x += r.randint(3, 8)
        for _ in range(r.randint(0, 2)): x = r.randint(4, p.w - 5); p.put(x, 3, YEL); p.put(x + 1, 3, YEL); p.put(x, 4, G3)
    for i, s in enumerate([24, 50, 66, 81]): add("verge", f"verge_{i}", 3, 1, verge, s)
    def creep(side):                                                                   # a lawn that has crossed its kerb on one side of a tile
        def fn(p, r):
            f = noise(r, 4, 32, 32); deep = r.uniform(5, 11)
            depth = [2 + (f(t, 3) * deep) * math.sin(math.pi * (t + .5) / T) ** .6 for t in range(T)]
            for t in range(T):
                n = int(depth[t])
                for k in range(n + 1):
                    x, y = {"n": (t, k), "s": (t, 15 - k), "w": (k, t), "e": (15 - k, t)}[side]; last = k == n
                    p.put(x, y, LAWN if not last else {"n": G3 if r.random() < .75 else G4, "s": G1, "w": G3, "e": G3}[side])
                if side == "s" and r.random() < .45: p.put(t, 14 - n, G2); p.put(t, 13 - n, G1)
                if side == "n" and r.random() < .3: p.put(t, n + 1, G3)
                if side in "we" and r.random() < .3: p.put({"w": n + 1, "e": 14 - n}[side], t, G2)
            if r.random() < .35: tuft(p, r, r.randint(4, 11), r.randint(6, 12), 3)
        return fn
    for side in "nesw":
        for i, s in enumerate([91, 97, 103, 109]): add("creep_" + side, f"creep_{side}_{i}", 1, 1, creep(side), s + ord(side))
    return P

def lay_out():
    """The sheet and its list of pieces, packed in shelves 16 tiles wide."""
    x = y = shelf = 0; cells = []
    for kind, name, w, h, im, lawn in make():
        if x + w > WIDE: x, y, shelf = 0, y + shelf, 0
        cells.append((kind, name, w, h, x, y, im, lawn)); x += w; shelf = max(shelf, h)
    high = y + shelf; sheet = al.Image(WIDE * T, 2 * high * T)
    for _, _, w, h, cx, cy, im, lawn in cells:
        for part, top in ((im, 0), (lawn, high)):
            for py in range(h * T):
                for px in range(w * T):
                    c = part.get(px, py)
                    if c[3]: sheet.set(cx * T + px, (top + cy) * T + py, c)
    return sheet, [{"id": n, "kind": k, "at": [cx, cy], "w": w, "h": h} for k, n, w, h, cx, cy, _, _ in cells]


def list_text(doc):
    row = json.dumps
    return ('{\n "amount": %s,\n "verge_share": %s,\n "creep_share": %s,\n "small_share": %s,\n "order": [\n  %s\n ],\n "pieces": [\n  %s\n ]\n}\n' % (
        row(doc["amount"]), row(doc["verge_share"]), row(doc["creep_share"]), row(doc["small_share"]),
        ",\n  ".join(row(o) for o in doc["order"]), ",\n  ".join(row(p) for p in doc["pieces"])))


def main():
    sheet, pieces = lay_out()
    with open(LIST, encoding="utf-8") as f:
        doc = json.load(f)
    if "--check" in sys.argv[1:]:
        have = al.read_png(SHEET)
        if (have.w, have.h, bytes(have.px)) != (sheet.w, sheet.h, bytes(sheet.px)) or doc["pieces"] != pieces:
            sys.exit("[STREET WEAR FAIL] the sheet or its pieces aren't what this script draws: run it without --check")
        print("[STREET WEAR OK] pieces=%d sheet=%dx%d" % (len(pieces), sheet.w, sheet.h)); return
    doc["pieces"] = pieces
    al.write_png(SHEET, sheet)
    with open(LIST, "w", encoding="utf-8") as f:
        f.write(list_text(doc))
    print("[STREET WEAR DRAWN] pieces=%d sheet=%dx%d" % (len(pieces), sheet.w, sheet.h))


if __name__ == "__main__":
    main()
