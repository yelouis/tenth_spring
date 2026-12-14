#!/usr/bin/env python3
"""tools/write_neighbours.py — Compute and write `neighbours` into game/config/famous_places.json (Item 180 / Decision 138).

Rule (docs/implementation_plan_caricature_rollout.md §4.2, docs/agent_execution_guide.md §3.2):
  1. Great-circle (haversine) distance in miles between Wayposts (R = 3958.8 mi) across all city & site entries.
  2. Each place takes its 3 nearest other places (ties broken by id), added symmetrically on both places.
  3. While the undirected graph has > 1 connected component, add the shortest cross-component link
     (ties broken by the sorted pair of ids (u, v)).
  4. Sort each place's `neighbours` list nearest first (ties broken by id).

Reads no file under docs/ (standing constraint 18).
"""

import argparse
import json
import math
import os
import sys

EARTH_RADIUS_MILES = 3958.8
NEAREST_K = 3
PLACE_KINDS = ("city", "site")


def haversine_miles(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Great-circle distance in miles between two WGS84 points using R = 3958.8 mi."""
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlam = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2.0) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlam / 2.0) ** 2
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
    return EARTH_RADIUS_MILES * c


def _find_root(parent: dict, x: str) -> str:
    while parent[x] != x:
        parent[x] = parent[parent[x]]
        x = parent[x]
    return x


def _union(parent: dict, a: str, b: str) -> bool:
    ra = _find_root(parent, a)
    rb = _find_root(parent, b)
    if ra == rb:
        return False
    if ra < rb:
        parent[rb] = ra
    else:
        parent[ra] = rb
    return True


def compute_neighbours(places: list) -> dict:
    """Compute canonical symmetric neighbour lists and joining links for all city/site entries.

    Returns:
        {
            "neighbours": {place_id: [neighbour_id, ...]},
            "edges": set of (u, v) with u < v,
            "joining_links": [(u, v), ...] in the order added,
            "distances": {(u, v): miles},
        }
    """
    coords = {}
    for entry in places:
        if not isinstance(entry, dict):
            continue
        if entry.get("kind") not in PLACE_KINDS:
            continue
        pid = str(entry.get("id", "")).strip()
        wp = entry.get("waypost")
        if not pid or not isinstance(wp, dict):
            raise ValueError(f"Place {pid!r} missing valid waypost")
        coords[pid] = (float(wp["lat"]), float(wp["lon"]))

    pids = sorted(coords.keys())
    distances = {}
    for i, u in enumerate(pids):
        lat_u, lon_u = coords[u]
        for j in range(i + 1, len(pids)):
            v = pids[j]
            lat_v, lon_v = coords[v]
            d = haversine_miles(lat_u, lon_u, lat_v, lon_v)
            distances[(u, v)] = d
            distances[(v, u)] = d

    edges = set()
    parent = {pid: pid for pid in pids}

    # Step 1: Each place takes its NEAREST_K nearest other places (ties by id), added symmetrically.
    k = min(NEAREST_K, max(0, len(pids) - 1))
    for u in pids:
        others = [v for v in pids if v != u]
        others.sort(key=lambda v: (distances[(u, v)], v))
        for v in others[:k]:
            edge = (u, v) if u < v else (v, u)
            edges.add(edge)
            _union(parent, edge[0], edge[1])

    # Step 2: While graph has > 1 connected component, add shortest cross-component link (ties by (u, v)).
    joining_links = []
    while len({_find_root(parent, p) for p in pids}) > 1:
        best = None
        for i, u in enumerate(pids):
            ru = _find_root(parent, u)
            for j in range(i + 1, len(pids)):
                v = pids[j]
                if ru == _find_root(parent, v):
                    continue
                cand = (distances[(u, v)], u, v)
                if best is None or cand < best:
                    best = cand
        if best is None:
            break
        _, u, v = best
        edge = (u, v)
        edges.add(edge)
        joining_links.append(edge)
        _union(parent, u, v)

    # Step 3: Build adjacency lists sorted nearest-first, ties broken by id.
    adj = {pid: [] for pid in pids}
    for u, v in edges:
        adj[u].append(v)
        adj[v].append(u)
    for u in pids:
        adj[u].sort(key=lambda v: (distances[(u, v)], v))

    return {
        "neighbours": adj,
        "edges": edges,
        "joining_links": joining_links,
        "distances": distances,
    }


def write_neighbours_file(config_path: str) -> dict:
    """Compute and write `neighbours` into `config_path` in-place, preserving formatting."""
    with open(config_path, "r", encoding="utf-8") as fh:
        places = json.load(fh)
    if not isinstance(places, list):
        raise ValueError("famous_places.json root must be a list")

    result = compute_neighbours(places)
    adj = result["neighbours"]
    for entry in places:
        if isinstance(entry, dict) and entry.get("kind") in PLACE_KINDS:
            entry["neighbours"] = adj[entry["id"]]

    payload = json.dumps(places, indent=2, ensure_ascii=False) + "\n"
    with open(config_path, "w", encoding="utf-8") as fh:
        fh.write(payload)
    return result


def main(argv=None) -> int:
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    default_path = os.path.join(repo_root, "game", "config", "famous_places.json")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config_path", nargs="?", default=default_path, help="Path to famous_places.json")
    args = parser.parse_args(argv)

    res = write_neighbours_file(args.config_path)
    print(
        f"[WRITE NEIGHBOURS OK] places={len(res['neighbours'])} "
        f"links={len(res['edges'])} joining={len(res['joining_links'])}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
