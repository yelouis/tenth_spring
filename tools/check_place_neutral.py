#!/usr/bin/env python3
"""tools/check_place_neutral.py: fail on hardcoded Washington DC literals in game code (Item 179).

Scans every `.gd` file under `game/` (excluding `game/tests/`) for:
  `washington-dc`, `washington_dc`, `Washington DC`, `"dc:`, or `'dc:`
outside the explicit file-and-line-range allow-list below.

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

# Explicit file-by-file, inclusive line-range allow-list (end=None means through EOF).
# Keep narrow; remove entries as later items retire them (e.g. tile_synth2.gd in round T).
ALLOWLIST = {
    # Developer-only demo/benchmark paths (--walk-bench, --walk-shot, demo videos).
    "game/scenes/main.gd": [(1365, None)],
    "game/world/map_view.gd": [(1650, 1650)],
    "game/scenes/measure_synth.gd": [(1, None)],
    # DC's grandfathered caricature baselines.
    "game/world/caricature/caricature_check.gd": [
        (70, 75),
        (128, 149),
        (1125, 1125),
        (1489, 1489),
    ],
    # Street-accurate builder and stamp table (retired in round T).
    "game/world/tile_synth/tile_synth2.gd": [(1, None)],
    # Curator Lin's DC field-kit reminder (Owen Bell retired in Item 188).
    "game/explore/field_obstacle_service.gd": [(19, 19)],
    # DC's own move scroll id (dc_lincoln_b1_sacred).
    "game/inventory/field_bag_service.gd": [(369, 369), (397, 397)],
    "game/world/interior/interior_view.gd": [(877, 877)],
    # Header comment referencing DC's 21 maps.
    "game/world/caricature/caricature_walker_grid.gd": [(6, 6)],
    # Thin compatibility wrappers kept for existing DC tests (Item 179).
    "game/world/interior/interior_map.gd": [(127, 131)],
}


def is_in_scope(rel_path):
    """True for any `.gd` file under `game/` except `game/tests/`."""
    rel = rel_path.replace(os.sep, "/")
    if not rel.startswith("game/") or not rel.endswith(".gd"):
        return False
    if rel.startswith("game/tests/"):
        return False
    return True


def is_line_allowed(rel_path, line_no, allowlist=None):
    """True when (rel_path, line_no) falls inside an allow-listed inclusive range."""
    table = ALLOWLIST if allowlist is None else allowlist
    rel = rel_path.replace(os.sep, "/")
    for start, end in table.get(rel, ()):
        if line_no >= start and (end is None or line_no <= end):
            return True
    return False


def check_text(rel_path, text, allowlist=None, forbidden_re=None):
    """Return list of `[PLACE NEUTRAL FAIL]` lines for one file."""
    rel = rel_path.replace(os.sep, "/")
    rx = FORBIDDEN_RE if forbidden_re is None else forbidden_re
    failures = []
    for line_no, line in enumerate(text.splitlines(), 1):
        match = rx.search(line)
        if match and not is_line_allowed(rel, line_no, allowlist):
            failures.append(f"[PLACE NEUTRAL FAIL] {rel}:{line_no}: {line.strip()}")
    return failures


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
    scanned = 0
    for rel in paths:
        text = read_text(repo_root, rel, rev=rev)
        if text is None:
            continue
        scanned += 1
        failures.extend(check_text(rel, text, allowlist=allowlist, forbidden_re=rx))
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
