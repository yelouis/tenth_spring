#!/usr/bin/env python3
"""tools/check_place_neutral.py: fail on hardcoded Washington DC literals in game code (Item 179).

Scans every `.gd` file under `game/` (excluding `game/tests/`) for:
  `washington-dc`, `washington_dc`, `Washington DC`, `"dc:`, or `'dc:`
outside the declarations the allow-list below names. It names a function or a constant, never a line number: a number
moves with every edit above it, and six items had to move one by hand (Item 264).

Modes:
  (default)       every `.gd` file under `game/` on disk (excluding `game/tests/`)
  --rev <commit>  every `.gd` file under `game/` in that commit's tree

Prints `[PLACE NEUTRAL OK] scanned <n> files` and exits 0, or prints one
`[PLACE NEUTRAL FAIL]` line per violation and exits 1.
Reads no file under docs/ (standing constraint 18).
"""

import argparse
import json
import os
import re
import subprocess
import sys

BASE_FORBIDDEN_PATTERN = r'washington-dc|washington_dc|Washington DC|"dc:|\'dc:'
DEFAULT_REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROSTER_REL_PATH = "game/config/neighbourhoods.json"

# file -> the top-level declarations in it that may name a city, or None for the whole file.
# Keep narrow. A row that allows nothing fails too, so it goes with the code it was for.
ALLOWLIST = {
    # Developer-only demo and benchmark paths (--walk-bench, --walk-shot, demo videos).
    "game/scenes/main.gd": (
        "_ensure_dc_demo_areas", "_start_walk_bench", "_start_walk_shot", "_start_tall_grass_demo", "_start_p6_walk_battle_video",
        "_start_p6_street_pokemon_video", "_start_p6_dexnav_video", "_tick_p6_dexnav_video", "_start_p6_pc_box_video", "_tick_p6_pc_box_video",
        "_start_p6_post_battle_video",
    ),
    "game/world/map_view.gd": ("find_walk_bench_plan",),
    "game/scenes/measure_synth.gd": None,
    # DC's grandfathered caricature baselines.
    "game/world/caricature/caricature_check.gd": ("DC_CLIFF_2_3_BASELINE", "DC_WATER_BASELINE"),
    # Curator Lin's DC field-kit reminder.
    "game/explore/field_obstacle_service.gd": ("CURATOR_LIN_INTERIOR_ID",),
    # Thin compatibility wrappers kept for existing DC tests (Item 179).
    "game/world/interior/interior_map.gd": ("list_dc_interior_paths", "list_all_dc_interior_paths"),
}

DECLARATION_RE = re.compile(r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?(?:func|const|var|enum|class|signal)\s+(\w+)")


def is_in_scope(rel_path):
    """True for any `.gd` file under `game/` except `game/tests/`."""
    rel = rel_path.replace(os.sep, "/")
    if not rel.startswith("game/") or not rel.endswith(".gd"):
        return False
    if rel.startswith("game/tests/"):
        return False
    return True


def declarations(text):
    """For each line, the name of the top-level declaration it belongs to ("" above the first)."""
    name = ""
    out = []
    for line in text.splitlines():
        match = DECLARATION_RE.match(line)
        if match:
            name = match.group(1)
        out.append(name)
    return out


def check_text(rel_path, text, allowlist=None, forbidden_re=None, used=None):
    """Return list of `[PLACE NEUTRAL FAIL]` lines for one file. `used` collects the allow-list rows that let something through."""
    rel = rel_path.replace(os.sep, "/")
    rx = FORBIDDEN_RE if forbidden_re is None else forbidden_re
    table = ALLOWLIST if allowlist is None else allowlist
    allowed = table.get(rel, ())
    failures = []
    for line_no, (line, name) in enumerate(zip(text.splitlines(), declarations(text)), 1):
        if not rx.search(line):
            continue
        if allowed is None or name in allowed:
            if used is not None:
                used.add((rel, "" if allowed is None else name))
            continue
        failures.append(f"[PLACE NEUTRAL FAIL] {rel}:{line_no}: {line.strip()} (in {name or 'the head of the file'}: read the city from the place being played)")
    return failures


def stale_rows(allowlist, used):
    """Allow-list rows that let nothing through any more."""
    out = []
    for rel, names in allowlist.items():
        for name in [""] if names is None else names:
            if (rel, name) not in used:
                out.append(f"[PLACE NEUTRAL FAIL] the allow-list's row {rel} {name or '(whole file)'} allows nothing: take it out of tools/check_place_neutral.py")
    return out


def _git(repo_root, args):
    res = subprocess.run(
        ["git"] + args,
        cwd=repo_root,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )
    return res.returncode, res.stdout


def list_paths(repo_root, rev=None):
    """Return sorted repo-relative paths of in-scope `.gd` files."""
    if rev:
        code, out = _git(repo_root, ["ls-tree", "-r", "--name-only", "-z", rev, "--", "game"])
        if code != 0:
            raise RuntimeError(f"git ls-tree failed for rev {rev!r} in {repo_root}")
        raw = [p for p in out.decode("utf-8", errors="surrogateescape").split("\0") if p]
        return sorted(p for p in raw if is_in_scope(p))

    game_dir = os.path.join(repo_root, "game")
    if not os.path.isdir(game_dir):
        return []
    found = []
    for dirpath, dirnames, filenames in os.walk(game_dir):
        dirnames.sort()
        rel_dir = os.path.relpath(dirpath, repo_root).replace(os.sep, "/")
        if rel_dir == "game/tests" or rel_dir.startswith("game/tests/"):
            dirnames[:] = []
            continue
        for fname in sorted(filenames):
            if not fname.endswith(".gd"):
                continue
            rel = os.path.join(rel_dir, fname).replace(os.sep, "/")
            if is_in_scope(rel):
                found.append(rel)
    return sorted(found)


def read_text(repo_root, rel_path, rev=None):
    if rev:
        code, out = _git(repo_root, ["show", f"{rev}:{rel_path}"])
        return out.decode("utf-8", errors="replace") if code == 0 else None
    full_path = os.path.join(repo_root, rel_path)
    if not os.path.isfile(full_path):
        return None
    with open(full_path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read()


def load_roster_city_slugs(repo_root, rev=None):
    """Return non-DC city slugs (and underscore variants) from neighbourhoods.json."""
    raw = read_text(repo_root, ROSTER_REL_PATH, rev=rev)
    if not raw:
        return []
    try:
        doc = json.loads(raw)
    except (ValueError, TypeError):
        return []
    cities = doc.get("cities", []) if isinstance(doc, dict) else []
    slugs = []
    seen = set()
    for city in cities:
        if not isinstance(city, dict):
            continue
        pid = str(city.get("place_id", "")).strip()
        if not pid.startswith("city:"):
            continue
        slug = pid[len("city:") :].strip()
        if not slug or slug == "washington-dc":
            continue
        for tok in (slug, slug.replace("-", "_")):
            if tok and tok not in seen:
                seen.add(tok)
                slugs.append(tok)
    return slugs


def build_forbidden_re(roster_slugs=None):
    """Compile place-neutral pattern from DC base patterns plus roster city slugs."""
    parts = [BASE_FORBIDDEN_PATTERN]
    for slug in roster_slugs or ():
        parts.append(rf"(?<![A-Za-z0-9_-]){re.escape(slug)}(?![A-Za-z0-9_-])")
    return re.compile("|".join(parts))


FORBIDDEN_RE = build_forbidden_re(load_roster_city_slugs(DEFAULT_REPO_ROOT))


def run(repo_root, rev=None, allowlist=None):
    """Return (scanned_count, failure_lines)."""
    paths = list_paths(repo_root, rev=rev)
    rx = build_forbidden_re(load_roster_city_slugs(repo_root, rev=rev))
    failures = []
    used = set()
    scanned = 0
    for rel in paths:
        text = read_text(repo_root, rel, rev=rev)
        if text is None:
            continue
        scanned += 1
        failures.extend(check_text(rel, text, allowlist=allowlist, forbidden_re=rx, used=used))
    # Only of the whole game as it is now: an old commit, or a test's own small folder, never had these rows.
    if rev is None and allowlist is None and os.path.realpath(repo_root) == os.path.realpath(DEFAULT_REPO_ROOT):
        failures.extend(stale_rows(ALLOWLIST, used))
    return scanned, failures


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rev", default=None, help="Check a git commit tree instead of disk.")
    parser.add_argument(
        "--root",
        default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        help="Repository root directory.",
    )
    args = parser.parse_args(argv)
    scanned, failures = run(args.root, rev=args.rev)
    if failures:
        for line in failures:
            print(line)
        print(f"[PLACE NEUTRAL FAIL] {len(failures)} violation(s) across {scanned} scanned files")
        return 1
    print(f"[PLACE NEUTRAL OK] scanned {scanned} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
