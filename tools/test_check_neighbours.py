#!/usr/bin/env python3
"""tools/test_check_neighbours.py — Unit and falsification tests for write_neighbours.py & check_neighbours.py (Item 180)."""

import copy
import json
import os
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS_DIR = os.path.join(REPO_ROOT, "tools")
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import check_neighbours as cn  # noqa: E402
import write_neighbours as wn  # noqa: E402


class TestNeighboursTools(unittest.TestCase):
    def setUp(self):
        self.config_path = os.path.join(REPO_ROOT, "game", "config", "famous_places.json")
        with open(self.config_path, "r", encoding="utf-8") as fh:
            self.canonical = json.load(fh)

    def test_canonical_file_passes_all_invariants(self):
        res = cn.validate_neighbours(self.canonical, check_canonical_counts=True)
        self.assertEqual(res["failures"], [], msg="\n".join(res["failures"]))
        self.assertEqual(res["places"], 87)
        self.assertEqual(res["links"], 170)
        self.assertEqual(res["joining"], 2)

    def test_dc_and_philadelphia_lists_nearest_first(self):
        by_id = {p["id"]: p for p in self.canonical}
        dc = by_id["city:washington-dc"]["neighbours"]
        phl = by_id["city:philadelphia"]["neighbours"]
        self.assertEqual(set(dc), cn.EXPECTED_DC_SET)
        self.assertEqual(set(phl), cn.EXPECTED_PHL_SET)
        # Verify nearest-first monotonic distances
        for src_id, nbrs in (("city:washington-dc", dc), ("city:philadelphia", phl)):
            w0 = by_id[src_id]["waypost"]
            dists = [
                wn.haversine_miles(w0["lat"], w0["lon"], by_id[n]["waypost"]["lat"], by_id[n]["waypost"]["lon"])
                for n in nbrs
            ]
            self.assertEqual(dists, sorted(dists))

    def test_r2_falsifier_one_way_link_detected(self):
        mutated = copy.deepcopy(self.canonical)
        for p in mutated:
            if p.get("id") == "city:washington-dc":
                p["neighbours"] = [n for n in p["neighbours"] if n != "city:philadelphia"]
                break
        res = cn.validate_neighbours(mutated, check_canonical_counts=True)
        self.assertTrue(
            any("one-way link" in f and "city:philadelphia" in f and "city:washington-dc" in f for f in res["failures"]),
            msg=f"Expected one-way link failure, got: {res['failures']}",
        )

    def test_wrong_order_fails_exact_rule_check(self):
        mutated = copy.deepcopy(self.canonical)
        for p in mutated:
            if p.get("id") == "city:washington-dc":
                p["neighbours"] = list(reversed(p["neighbours"]))
                break
        res = cn.validate_neighbours(mutated, check_canonical_counts=True)
        self.assertTrue(any("rule mismatch for city:washington-dc" in f for f in res["failures"]))

    def test_unknown_neighbour_id_fails(self):
        mutated = copy.deepcopy(self.canonical)
        for p in mutated:
            if p.get("id") == "city:washington-dc":
                p["neighbours"].append("city:atlantis")
                break
        res = cn.validate_neighbours(mutated, check_canonical_counts=True)
        self.assertTrue(any("unknown neighbour id 'city:atlantis'" in f for f in res["failures"]))

    def test_synthetic_two_component_joining_link_and_tie_break(self):
        # Two distant clusters of 4 places each -> 3-nearest creates 2 components, joining step connects shortest bridge
        pts = [
            ("city:a1", 40.00, -75.00),
            ("city:a2", 40.05, -75.00),
            ("city:a3", 40.00, -75.05),
            ("city:a4", 40.05, -75.05),
            ("city:b1", 40.00, -85.00),
            ("city:b2", 40.05, -85.00),
            ("city:b3", 40.00, -85.05),
            ("city:b4", 40.05, -85.05),
        ]
        fixture = [
            {"id": pid, "kind": "city", "waypost": {"name": pid, "lat": lat, "lon": lon}}
            for pid, lat, lon in pts
        ]
        comp = wn.compute_neighbours(fixture)
        self.assertEqual(len(comp["joining_links"]), 1)
        # Shortest bridge between -75.05 and -85.00 is a3/a4 to b1/b2; tie-break picks ("city:a3", "city:b1") or ("city:a4", "city:b2")
        # At higher latitude 40.05, longitude degree is slightly shorter than at 40.00, so (a4, b2) is strictly shortest!
        self.assertEqual(comp["joining_links"][0], ("city:a4", "city:b2"))
        for entry in fixture:
            entry["neighbours"] = comp["neighbours"][entry["id"]]
        res = cn.validate_neighbours(fixture, check_canonical_counts=False)
        self.assertEqual(res["failures"], [])

    def test_write_neighbours_determinism_on_scratch_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = os.path.join(tmp, "famous_places.json")
            stripped = copy.deepcopy(self.canonical)
            for item in stripped:
                item.pop("neighbours", None)
            with open(p, "w", encoding="utf-8") as fh:
                json.dump(stripped, fh, indent=2, ensure_ascii=False)
                fh.write("\n")
            wn.write_neighbours_file(p)
            with open(p, "rb") as fh:
                run1 = fh.read()
            wn.write_neighbours_file(p)
            with open(p, "rb") as fh:
                run2 = fh.read()
            self.assertEqual(run1, run2)

    def test_cli_output_exact(self):
        script = os.path.join(TOOLS_DIR, "check_neighbours.py")
        r = subprocess.run([sys.executable, "-I", script], capture_output=True, text=True, check=False)
        self.assertEqual(r.returncode, 0, msg=r.stdout + r.stderr)
        self.assertEqual(r.stdout.strip(), "[NEIGHBOURS OK] places=87 links=170 joining=2")


if __name__ == "__main__":
    unittest.main()
