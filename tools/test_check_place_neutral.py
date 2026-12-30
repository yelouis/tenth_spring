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

    def test_allowlist_names_a_declaration(self):
        al = {"game/example/foo.gd": ("DEMO", "_start_demo")}
        text = "\n".join([
            "extends RefCounted",
            "## the first city, Washington DC",
            "const DEMO := {",
            '\t"hood:washington-dc:georgetown": 1,',
            "}",
            'var bad := "city:washington-dc"',
            "static func _start_demo() -> void:",
            '\tload_place("city:washington-dc")',
            "",
            "# a note between two functions",
            '\tload_place("dc:camp-infirmary")',
            "func play() -> void:",
            '\tload_place("city:washington-dc")',
        ])
        found = [f.split(": ")[0].split(":")[1] for f in (x.replace("[PLACE NEUTRAL FAIL] ", "") for x in cpn.check_text("game/example/foo.gd", text, allowlist=al))]
        self.assertEqual(found, ["2", "6", "13"])

    def test_a_line_added_above_changes_nothing(self):
        """Six items moved a line number by hand because something was added above it."""
        for rel in ("game/world/map_view.gd", "game/world/interior/interior_map.gd", "game/explore/field_obstacle_service.gd"):
            text = cpn.read_text(REPO_ROOT, rel)
            self.assertEqual(cpn.check_text(rel, text), [], msg=rel)
            first, rest = text.split("\n", 1)
            self.assertEqual(cpn.check_text(rel, first + "\n" + "# one more line\n" * 9 + rest), [], msg=rel)

    def test_a_city_named_at_the_end_of_the_main_scene(self):
        """Everything after main.gd's line 1365 used to be allowed."""
        rel = "game/scenes/main.gd"
        text = cpn.read_text(REPO_ROOT, rel)
        failures = cpn.check_text(rel, text + '\nfunc open_first_city() -> void:\n\tload_place("city:washington-dc")\n')
        self.assertEqual(len(failures), 1)
        self.assertIn("in open_first_city", failures[0])

    def test_a_row_that_allows_nothing_fails(self):
        used = set()
        al = {"game/a.gd": ("demo", "gone"), "game/b.gd": None}
        cpn.check_text("game/a.gd", 'func demo() -> void:\n\tplay("city:washington-dc")\n', allowlist=al, used=used)
        rows = cpn.stale_rows(al, used)
        self.assertEqual(len(rows), 2)
        self.assertIn("game/a.gd gone", rows[0])
        self.assertIn("game/b.gd (whole file)", rows[1])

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

    def test_roster_cities_slugs_and_boundaries(self):
        samples = [
            ('var lid := "new-york:line-r"', "new-york"),
            ('var p := ldir.path_join("pittsburgh")', "pittsburgh"),
            ('var q := "new_york"', "new_york"),
            ('var r := "philadelphia"', "philadelphia"),
        ]
        for line, expected_tok in samples:
            failures = cpn.check_text("game/world/example.gd", f"extends RefCounted\n{line}\n")
            self.assertEqual(len(failures), 1, msg=f"expected failure for {line}: {failures}")
            self.assertIn(expected_tok, failures[0])

        # Longer word containing a city slug passes whole-word boundary check
        self.assertEqual(
            cpn.check_text("game/world/example.gd", 'var s := "new-yorker"\nvar t := "new_yorker"\n'),
            [],
        )
        # Test file remains out of scope even with non-DC city names
        self.assertFalse(cpn.is_in_scope("game/tests/new_york_test.gd"))

    def test_roster_drives_forbidden_city_list(self):
        import json
        with tempfile.TemporaryDirectory() as tmp:
            os.makedirs(os.path.join(tmp, "game", "config"))
            os.makedirs(os.path.join(tmp, "game", "world"))
            os.makedirs(os.path.join(tmp, "game", "tests"))
            nh_path = os.path.join(tmp, "game", "config", "neighbourhoods.json")
            with open(nh_path, "w", encoding="utf-8") as fh:
                json.dump({"cities": [{"place_id": "city:washington-dc"}, {"place_id": "city:pittsburgh"}]}, fh)
            with open(os.path.join(tmp, "game", "world", "probe.gd"), "w", encoding="utf-8") as fh:
                fh.write('var a := "new-york:line-r"\n')
            with open(os.path.join(tmp, "game", "tests", "probe_test.gd"), "w", encoding="utf-8") as fh:
                fh.write('var b := "pittsburgh"\n')
            scanned, failures = cpn.run(tmp)
            self.assertEqual(scanned, 1)
            self.assertEqual(failures, [], msg="new-york must pass when omitted from roster")

            with open(os.path.join(tmp, "game", "world", "probe2.gd"), "w", encoding="utf-8") as fh:
                fh.write('var b := path_join("pittsburgh")\n')
            scanned2, failures2 = cpn.run(tmp)
            self.assertEqual(scanned2, 2)
            self.assertEqual(len(failures2), 1)
            self.assertIn("game/world/probe2.gd:1", failures2[0])
            self.assertIn("pittsburgh", failures2[0])

    def test_rev_mode_reads_roster_from_commit_tree(self):
        import json
        with tempfile.TemporaryDirectory() as tmp:
            os.makedirs(os.path.join(tmp, "game", "config"))
            os.makedirs(os.path.join(tmp, "game", "world"))
            _git(tmp, "init")
            _git(tmp, "config", "user.email", "test@example.com")
            _git(tmp, "config", "user.name", "Test")
            with open(os.path.join(tmp, "game", "config", "neighbourhoods.json"), "w", encoding="utf-8") as fh:
                json.dump({"cities": [{"place_id": "city:washington-dc"}]}, fh)
            with open(os.path.join(tmp, "game", "world", "probe.gd"), "w", encoding="utf-8") as fh:
                fh.write('var s := "new-york:line-r"\n')
            _git(tmp, "add", ".")
            _git(tmp, "commit", "-m", "rev1")
            r1 = _git(tmp, "rev-parse", "HEAD").stdout.decode().strip()

            with open(os.path.join(tmp, "game", "config", "neighbourhoods.json"), "w", encoding="utf-8") as fh:
                json.dump({"cities": [{"place_id": "city:washington-dc"}, {"place_id": "city:new-york"}]}, fh)
            _git(tmp, "add", ".")
            _git(tmp, "commit", "-m", "rev2")
            r2 = _git(tmp, "rev-parse", "HEAD").stdout.decode().strip()

            scanned1, f1 = cpn.run(tmp, rev=r1)
            self.assertEqual(scanned1, 1)
            self.assertEqual(f1, [], msg="rev1 roster lacks new-york so rev1 must pass")
            scanned2, f2 = cpn.run(tmp, rev=r2)
            self.assertEqual(scanned2, 1)
            self.assertEqual(len(f2), 1)
            self.assertIn("game/world/probe.gd:1", f2[0])


if __name__ == "__main__":
    unittest.main()
