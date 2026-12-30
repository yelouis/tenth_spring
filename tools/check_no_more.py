#!/usr/bin/env python3
"""tools/check_no_more.py: three habits the game already has too much of, and may not get more of (Items 263a, 263b, 263c).

  unused  a function in the game that nothing in the game calls. Nine Wardens' perks, the fog-swollen Pokémon and the Echo's battle were built and
          tested, and no player could meet them, because only their tests called them (F230, F231).
          Call it from the game. If only a test needs it, end its name in _for_test. If nothing needs it, take it out.
  boxes   one of the engine's own boxes, letters or buttons on a screen (Label, Button, Panel, StyleBoxFlat, ...). The human sent back the country
          map, the first screen and Home for looking like that (F213, Decisions 170 and 181), and such a box cuts its words (F226, F229).
          Use ScreenKit.word_window(), message_box() or set_words() (game/ui/screen_kit.gd), or MapPlate over the map (game/ui/map_plate.gd).
  words   a spoken sentence written inside the code of a quest or the story. Nobody checks it against a talk file, and the player may get a name or a
          number that has stopped being true (F208, F218, F232).
          Put it in the data beside the other lines (game/config/ or game/data/), in the reviewer's words (Decision 126).

What was there on the day each rule came stands in tools/no_more_baseline.json. A count in it may fall and never rise. When one falls, run
  python3 -I tools/check_no_more.py --tighten
which can only lower it, and commit the file with the change.

An exception stands at the end of the line itself, and needs the human's decision and a last day:
  # allowed: <why>; until 2027-02-28; Decision 190

Modes:
  (default)       the files on disk
  --rev <commit>  that commit's tree
  --against <commit>  that commit's own counts stand in for the baseline: did a later change add more?
Prints `[NO MORE OK] unused=<n> boxes=<n> words=<n>` and exits 0, or one `[NO MORE FAIL]` line for each new one and exits 1.
Reads no file under docs/ (standing constraint 18).
"""

import argparse
import collections
import datetime
import json
import os
import re
import subprocess
import sys

BASELINE = "tools/no_more_baseline.json"
RULES = ("unused", "boxes", "words")
WHAT_TO_DO = {
    "unused": "nothing in the game calls it. Call it from the game, end its name in _for_test if only a test needs it, or take it out",
    "boxes": "a plain engine box. Use ScreenKit.word_window(), message_box() or set_words() (game/ui/screen_kit.gd), or MapPlate over the map (game/ui/map_plate.gd)",
    "words": "a spoken sentence in code. Put it in the data beside the other lines (game/config/ or game/data/), in the reviewer's words",
}
WIDGETS = "Label|Button|PanelContainer|Panel|RichTextLabel|ProgressBar|OptionButton|ItemList|LineEdit|TextEdit|CheckBox|CheckButton|StyleBoxFlat"
BOX_GD = re.compile(r"\b(%s)\.new\(\)" % WIDGETS)
BOX_TSCN = re.compile(r'type="(%s)"' % WIDGETS)
KITS = ("game/ui/screen_kit.gd", "game/ui/map_plate.gd")
WORDS_IN = ("game/story/", "game/quests/")
FUNC = re.compile(r"^\s*(?:static\s+)?func\s+(\w+)")
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"')
FOR_MACHINES = re.compile(r"\b(push_error|push_warning|print|printerr|print_rich|assert)\(")
ALLOWED = re.compile(r"#\s*allowed:\s*(\S.*?);\s*until\s+(\d{4}-\d{2}-\d{2});\s*Decision\s+\d+")
# What the engine itself calls by name.
ENGINE = re.compile(
    r"^_(init|static_init|ready|process|physics_process|enter_tree|exit_tree|input|unhandled_input|unhandled_key_input|shortcut_input|gui_input|draw|"
    r"notification|to_string|get|set|get_property_list|validate_property|get_configuration_warnings|has_point|get_minimum_size|get_drag_data|"
    r"can_drop_data|drop_data|make_custom_tooltip|get_tooltip|initialize|finalize)$"
)


def without_comment(line):
    """The line up to its comment. A # inside a string is not one."""
    quote = ""
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == quote:
                quote = ""
        elif c in "\"'":
            quote = c
        elif c == "#":
            return line[:i]
        i += 1
    return line


def is_allowed(line, today):
    m = ALLOWED.search(line)
    if not m:
        return False
    try:
        return datetime.date.fromisoformat(m.group(2)) >= today
    except ValueError:
        return False


def is_sentence(text):
    """Four words or more, begun like a sentence and ended like one."""
    t = text.strip()
    return bool(re.match(r"[A-Z%{“]", t)) and bool(re.search(r"[.!?…]$", t)) and len(re.findall(r"[A-Za-z’']{2,}", t)) >= 4


def scan(files, today=None):
    """files: path -> text. Returns rule -> {path: [(line number, what)]}."""
    today = today or datetime.date.today()
    found = {r: collections.defaultdict(list) for r in RULES}
    said = collections.Counter()
    funcs = []
    for path, text in files.items():
        gd = path.endswith(".gd")
        lines = text.split("\n")
        bare = [without_comment(l) for l in lines] if gd else lines
        for t in bare:
            said.update(re.findall(r"\w+", t))
        if not path.startswith("game/"):
            continue
        for n, (line, code) in enumerate(zip(lines, bare), 1):
            if gd:
                m = FUNC.match(code)
                if m and not ENGINE.match(m.group(1)):
                    funcs.append((path, n, m.group(1), is_allowed(line, today)))
            if path not in KITS and (gd or path.endswith(".tscn")):
                for m in (BOX_GD if gd else BOX_TSCN).finditer(code):
                    if not is_allowed(line, today):
                        found["boxes"][path].append((n, m.group(1)))
            if gd and path.startswith(WORDS_IN) and not FOR_MACHINES.search(code) and not is_allowed(line, today):
                for m in STRING.finditer(code):
                    if is_sentence(m.group(1)):
                        found["words"][path].append((n, '"%s"' % m.group(1)[:60]))
    declared = collections.Counter(name for _, _, name, _ in funcs)
    for path, n, name, allowed in funcs:
        if said[name] == declared[name] and not allowed and not name.endswith(("_for_test", "_for_tests")):
            found["unused"][path].append((n, name))
    return {r: dict(v) for r, v in found.items()}


def in_scope(path):
    if path.startswith("game/"):
        return not path.startswith(("game/tests/", "game/assets/", "game/addons/")) and path.endswith((".gd", ".tscn", ".tres", ".json", ".godot"))
    # The tools' own Godot scripts call into the game. A Python tool can't: a name in one is a list, or another function of that name.
    return path.startswith("tools/") and path.endswith(".gd")


def read_files(root, rev=None):
    if rev:
        names = subprocess.run(["git", "ls-tree", "-r", "--name-only", "-z", rev, "--", "game", "tools"], cwd=root, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if names.returncode != 0:
            raise RuntimeError("no such commit here: %s" % rev)
        paths = sorted(p for p in names.stdout.decode("utf-8").split("\0") if p and in_scope(p))
        ask = "".join("%s:%s\n" % (rev, p) for p in paths).encode("utf-8")
        raw = subprocess.run(["git", "cat-file", "--batch"], cwd=root, input=ask, stdout=subprocess.PIPE).stdout
        out, at = {}, 0
        for p in paths:
            end = raw.index(b"\n", at)
            size = int(raw[at:end].split()[-1])
            out[p] = raw[end + 1:end + 1 + size].decode("utf-8", "replace")
            at = end + 1 + size + 1
        return out
    out = {}
    for top in ("game", "tools"):
        for folder, inside, names in os.walk(os.path.join(root, top)):
            inside[:] = sorted(d for d in inside if not d.startswith(".") and d != "__pycache__")
            for name in sorted(names):
                rel = os.path.relpath(os.path.join(folder, name), root).replace(os.sep, "/")
                if in_scope(rel):
                    with open(os.path.join(folder, name), encoding="utf-8", errors="replace") as fh:
                        out[rel] = fh.read()
    return out


def rows_of(found):
    """What the baseline holds: names for functions (a function may move to another file), counts for the rest."""
    out = {"unused": sorted({name for hits in found["unused"].values() for _, name in hits})}
    for rule in RULES[1:]:
        out[rule] = {p: len(h) for p, h in sorted(found[rule].items())}
    return out


def size(rows, rule):
    return len(rows[rule]) if rule == "unused" else sum(rows[rule].values())


def compare(found, base):
    """(failure lines, whether the baseline can be lowered)."""
    now = rows_of(found)
    fails = []
    for path, hits in sorted(found["unused"].items()):
        for n, name in hits:
            if name not in base["unused"]:
                fails.append("[NO MORE FAIL] unused %s:%d %s(): %s." % (path, n, name, WHAT_TO_DO["unused"]))
    for rule in RULES[1:]:
        # One may move to another file; the game as a whole gets no more of them.
        if size(now, rule) <= size(base, rule):
            continue
        for path, hits in sorted(found[rule].items()):
            had = base[rule].get(path, 0)
            if len(hits) > had:
                fails.append("[NO MORE FAIL] %s %s has %d, and had %d (lines %s): %s." % (
                    rule, path, len(hits), had, ", ".join("%d %s" % h for h in hits[-6:]), WHAT_TO_DO[rule]))
    return fails, now != {r: base[r] for r in RULES}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--rev", default="")
    ap.add_argument("--against", default="")
    ap.add_argument("--tighten", action="store_true")
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    a = ap.parse_args(argv)
    found = scan(read_files(a.root, a.rev or None))
    now = rows_of(found)
    path = os.path.join(a.root, BASELINE)
    if a.against:
        base = rows_of(scan(read_files(a.root, a.against)))
    else:
        with open(path, encoding="utf-8") as fh:
            base = json.load(fh)
    fails, moved = compare(found, base)
    for line in fails:
        print(line)
    if fails:
        return 1
    if a.tighten:
        with open(path, "w", encoding="utf-8") as fh:
            json.dump({"about": base["about"], **now}, fh, ensure_ascii=False, indent=1)
            fh.write("\n")
    elif moved and not a.against:
        print("[NO MORE FAIL] %s holds more than the game has now, or another file than the one it is in. Good: run python3 -I tools/check_no_more.py --tighten, which can only lower it, and commit the file." % BASELINE)
        return 1
    print("[NO MORE OK] " + " ".join("%s=%d" % (r, size(now, r)) for r in RULES))
    return 0


if __name__ == "__main__":
    sys.exit(main())
