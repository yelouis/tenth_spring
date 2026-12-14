#!/usr/bin/env python3
"""Unit tests for tools/check_place_neutral.py (Item 179)."""

import os
import subprocess
import sys
import tempfile
import unittest

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import check_place_neutral as cpn  # noqa: E402


def _git(cwd, *args):
    return subprocess.run(
        ["git"] + list(args),
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


class PatternAndAllowlistTests(unittest.TestCase):
    def test_each_forbidden_pattern_fails_outside_allowlist(self):
        samples = [
            ('var p := "city:washington-dc"', "washington-dc"),
            ("const FLAG := 'washington_dc_done'", "washington_dc"),
            ('var label := "Washington DC Postcards"', "Washington DC"),
            ('var id := "dc:camp-infirmary"', '"dc:'),
            ("var id := 'dc:air-and-space'", "'dc:"),
        ]
        for line, expected_token in samples:
            failures = cpn.check_text("game/quests/example.gd", f"extends RefCounted\n{line}\n")
            self.assertEqual(len(failures), 1, msg=f"expected failure for {line}")
            self.assertIn("game/quests/example.gd:2", failures[0])
            self.assertIn(expected_token, failures[0])

    def test_known_false_hits_pass(self):
        cases = {
            "game/world/gen5_cells.gd": 'var dc := 12\nvar state := "Washington"\n',
            "game/ui/move_learn_prompt.gd": 'var dc_text := "Done"\n',
            "game/ui/town_map_canvas.gd": 'var region := "Washington State"\nvar place := "city:seattle"\n',
            "game/world/caricature/caricature_map.gd": "for dc_v in doors:\n\tpass\n",
        }
        for rel, body in cases.items():
            self.assertEqual(cpn.check_text(rel, body), [], msg=f"false hit in {rel}")

    def test_allowlist_line_range_boundaries(self):
        al = {"game/example/foo.gd": [(3, 4)]}
        text = "\n".join([
            "extends RefCounted",
            'var bad_before := "city:washington-dc"',
            'var ok_start := "city:washington-dc"',
            'var ok_end := "dc:camp-infirmary"',
            'var bad_after := "city:washington-dc"',
        ])
        failures = cpn.check_text("game/example/foo.gd", text, allowlist=al)
        self.assertEqual(len(failures), 2)
        self.assertIn("game/example/foo.gd:2", failures[0])
        self.assertIn("game/example/foo.gd:5", failures[1])

    def test_open_ended_allowlist_range(self):
        al = {"game/scenes/main.gd": [(4, None)]}
        text = "\n".join([
            "extends Node2D",
            "# line 2",
            'var bad := "city:washington-dc"',
            'var ok_4 := "city:washington-dc"',
            'var ok_5 := "dc:brownstone"',
        ])
        failures = cpn.check_text("game/scenes/main.gd", text, allowlist=al)
        self.assertEqual(len(failures), 1)
        self.assertIn("game/scenes/main.gd:3", failures[0])

    def test_scope_excludes_tests_and_non_gd(self):
        self.assertTrue(cpn.is_in_scope("game/quests/quest_engine.gd"))
        self.assertTrue(cpn.is_in_scope("game/world/map_view.gd"))
        self.assertFalse(cpn.is_in_scope("game/tests/place_neutral_test.gd"))
        self.assertFalse(cpn.is_in_scope("game/tests/sub/foo.gd"))
        self.assertFalse(cpn.is_in_scope("game/config/neighbourhoods.json"))
        self.assertFalse(cpn.is_in_scope("tools/check_place_neutral.py"))
        self.assertFalse(cpn.is_in_scope("docs/implementation_plan_caricature_rollout.md"))


class DiskAndRepoTests(unittest.TestCase):
    def test_disk_scan_catches_untracked_gd_and_ignores_tests(self):
        with tempfile.TemporaryDirectory() as tmp:
            os.makedirs(os.path.join(tmp, "game", "quests"))
            os.makedirs(os.path.join(tmp, "game", "tests"))
            with open(os.path.join(tmp, "game", "quests", "clean.gd"), "w", encoding="utf-8") as fh:
                fh.write('var pid := "city:philadelphia"\n')
            with open(os.path.join(tmp, "game", "quests", "leaky.gd"), "w", encoding="utf-8") as fh:
                fh.write('var pid := "city:washington-dc"\n')
            with open(os.path.join(tmp, "game", "tests", "dc_test.gd"), "w", encoding="utf-8") as fh:
                fh.write('var pid := "city:washington-dc"\n')
            scanned, failures = cpn.run(tmp)
            self.assertEqual(scanned, 2)
            self.assertEqual(len(failures), 1)
            self.assertIn("game/quests/leaky.gd:1", failures[0])

    def test_pre_item_179_baseline_fails(self):
        if _git(REPO_ROOT, "cat-file", "-e", "0bd90be^{commit}").returncode != 0:
            self.skipTest("0bd90be is not in this clone")
        scanned, failures = cpn.run(REPO_ROOT, rev="0bd90be")
        self.assertGreater(scanned, 50)
        joined = "\n".join(failures)
        for expected_file in (
            "game/quests/quest_engine.gd",
            "game/explore/interior_clear_service.gd",
            "game/explore/doorway_search_service.gd",
            "game/quests/journal_service.gd",
        ):
            self.assertIn(expected_file, joined)

    def test_working_tree_passes(self):
        scanned, failures = cpn.run(REPO_ROOT)
        self.assertGreater(scanned, 50)
        self.assertEqual(failures, [], msg="\n".join(failures))


if __name__ == "__main__":
    unittest.main()
