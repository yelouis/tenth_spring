#!/usr/bin/env python3
"""tools/check_neighbours.py — Verify `neighbours` in game/config/famous_places.json (Item 180 / Decision 138).

Checks:
  1. Every city and site has a valid `neighbours` list (no unknown ids, no self-links, no duplicates).
  2. Every link is bidirectional (fails naming any one-way link).
  3. The graph is connected (every place reaches every other).
  4. Canonical Decision 138 invariants (when checking the full 87-place map):
     - 87 places, 170 undirected links, degree 3..7 per place,
     - 2 joining links: site:meteor-crater <-> site:white-sands and site:congaree <-> site:kennedy-space-center,
     - exact DC and Philadelphia neighbour sets.
  5. Exact match (including nearest-first ordering) against the recomputed haversine rule in write_neighbours.py.

Prints `[NEIGHBOURS OK] places=87 links=170 joining=2` and exits 0, or prints `[NEIGHBOURS FAIL] ...` and exits 1.
Reads no file under docs/ (standing constraint 18).
"""

import argparse
from collections import deque
import json
import os
import sys

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

from write_neighbours import PLACE_KINDS, compute_neighbours  # noqa: E402

EXPECTED_PLACES = 87
EXPECTED_LINKS = 170
EXPECTED_MIN_DEGREE = 3
EXPECTED_MAX_DEGREE = 7
EXPECTED_JOINING_LINKS = {
    ("site:meteor-crater", "site:white-sands"),
    ("site:congaree", "site:kennedy-space-center"),
}
EXPECTED_DC_SET = {
    "city:philadelphia",
    "city:pittsburgh",
    "site:cherry-springs",
    "site:wright-brothers",
    "site:cape-hatteras",
}
EXPECTED_PHL_SET = {
    "city:washington-dc",
    "city:new-york",
    "site:cherry-springs",
    "site:thomas-edison",
    "site:wright-brothers",
}


def validate_neighbours(places: list, check_canonical_counts: bool = True) -> dict:
    """Validate `neighbours` lists in `places`. Returns {"failures": [...], "places": int, "links": int, "joining": int}."""
    failures = []
    if not isinstance(places, list):
        return {"failures": ["[NEIGHBOURS FAIL] root JSON must be a list"], "places": 0, "links": 0, "joining": 0}

    place_entries = {}
    for entry in places:
        if not isinstance(entry, dict):
            continue
        kind = entry.get("kind", "")
        pid = str(entry.get("id", "")).strip()
        if kind in PLACE_KINDS:
            if not pid:
                failures.append("[NEIGHBOURS FAIL] city/site entry missing id")
                continue
            place_entries[pid] = entry
        elif "neighbours" in entry:
            failures.append(f"[NEIGHBOURS FAIL] non-place entry {pid!r} (kind={kind!r}) must not carry neighbours")

    valid_ids = set(place_entries.keys())
    actual_adj = {}

    for pid in sorted(valid_ids):
        entry = place_entries[pid]
        raw = entry.get("neighbours")
        if not isinstance(raw, list):
            failures.append(f"[NEIGHBOURS FAIL] {pid}: missing or non-list neighbours field")
            actual_adj[pid] = []
            continue
        seen = set()
        cleaned = []
        for nid in raw:
            if not isinstance(nid, str) or not nid.strip():
                failures.append(f"[NEIGHBOURS FAIL] {pid}: invalid neighbour entry {nid!r}")
                continue
            if nid == pid:
                failures.append(f"[NEIGHBOURS FAIL] {pid}: self-link in neighbours")
                continue
            if nid not in valid_ids:
                failures.append(f"[NEIGHBOURS FAIL] {pid}: unknown neighbour id {nid!r}")
                continue
            if nid in seen:
                failures.append(f"[NEIGHBOURS FAIL] {pid}: duplicate neighbour {nid!r}")
                continue
            seen.add(nid)
            cleaned.append(nid)
        actual_adj[pid] = cleaned

    # Bidirectional check (explicitly names every one-way link for R2 falsifier)
    undirected_edges = set()
    for u in sorted(valid_ids):
        for v in actual_adj[u]:
            if u not in actual_adj.get(v, []):
                failures.append(
                    f"[NEIGHBOURS FAIL] one-way link: {u} -> {v} ({v} does not list {u})"
                )
            else:
                undirected_edges.add((u, v) if u < v else (v, u))

    # Connectivity check across actual symmetric links
    if valid_ids:
        start = min(valid_ids)
        visited = {start}
        queue = deque([start])
        while queue:
            cur = queue.popleft()
            for nxt in actual_adj.get(cur, []):
                if nxt not in visited and cur in actual_adj.get(nxt, []):
                    visited.add(nxt)
                    queue.append(nxt)
        if len(visited) != len(valid_ids):
            missing = sorted(valid_ids - visited)
            failures.append(
                f"[NEIGHBOURS FAIL] graph disconnected: {len(visited)}/{len(valid_ids)} reachable (first unreachable: {missing[0]})"
            )

    # Recompute exact rule and compare
    computed = compute_neighbours(places)
    expected_adj = computed["neighbours"]
    joining_links = computed["joining_links"]

    for pid in sorted(valid_ids):
        if actual_adj.get(pid) != expected_adj.get(pid):
            failures.append(
                f"[NEIGHBOURS FAIL] rule mismatch for {pid}: actual={actual_adj.get(pid)} expected={expected_adj.get(pid)}"
            )

    if check_canonical_counts:
        if len(valid_ids) != EXPECTED_PLACES:
            failures.append(f"[NEIGHBOURS FAIL] expected {EXPECTED_PLACES} places, got {len(valid_ids)}")
        if len(undirected_edges) != EXPECTED_LINKS:
            failures.append(f"[NEIGHBOURS FAIL] expected {EXPECTED_LINKS} undirected links, got {len(undirected_edges)}")
        degrees = [len(actual_adj[p]) for p in valid_ids]
        if degrees and (min(degrees) < EXPECTED_MIN_DEGREE or max(degrees) > EXPECTED_MAX_DEGREE):
            failures.append(
                f"[NEIGHBOURS FAIL] degree range [{min(degrees)}, {max(degrees)}] outside [{EXPECTED_MIN_DEGREE}, {EXPECTED_MAX_DEGREE}]"
            )
        actual_joining = {tuple(sorted(pair)) for pair in joining_links}
        if actual_joining != EXPECTED_JOINING_LINKS:
            failures.append(
                f"[NEIGHBOURS FAIL] joining links mismatch: got {sorted(actual_joining)} expected {sorted(EXPECTED_JOINING_LINKS)}"
            )
        dc_set = set(actual_adj.get("city:washington-dc", []))
        if dc_set != EXPECTED_DC_SET:
            failures.append(
                f"[NEIGHBOURS FAIL] city:washington-dc set mismatch: got {sorted(dc_set)} expected {sorted(EXPECTED_DC_SET)}"
            )
        phl_set = set(actual_adj.get("city:philadelphia", []))
        if phl_set != EXPECTED_PHL_SET:
            failures.append(
                f"[NEIGHBOURS FAIL] city:philadelphia set mismatch: got {sorted(phl_set)} expected {sorted(EXPECTED_PHL_SET)}"
            )

    return {
        "failures": failures,
        "places": len(valid_ids),
        "links": len(undirected_edges),
        "joining": len(joining_links),
    }


def check_file(config_path: str, check_canonical_counts: bool = True) -> dict:
    with open(config_path, "r", encoding="utf-8") as fh:
        places = json.load(fh)
    return validate_neighbours(places, check_canonical_counts=check_canonical_counts)


def main(argv=None) -> int:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    default_path = os.path.join(repo_root, "game", "config", "famous_places.json")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config_path", nargs="?", default=default_path, help="Path to famous_places.json")
    args = parser.parse_args(argv)

    res = check_file(args.config_path, check_canonical_counts=True)
    if res["failures"]:
        for line in res["failures"]:
            print(line)
        return 1
    print(f"[NEIGHBOURS OK] places={res['places']} links={res['links']} joining={res['joining']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
