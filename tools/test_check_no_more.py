#!/usr/bin/env python3
"""Unit tests for tools/check_no_more.py (Item 263)."""

import contextlib
import datetime
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import check_no_more as cnm  # noqa: E402

TODAY = datetime.date(2027, 1, 15)


def hits(files, rule):
    return {p: [what for _, what in h] for p, h in cnm.scan(files, TODAY).get(rule, {}).items()}


def run(*args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = cnm.main(list(args))
    return code, out.getvalue()


def has_commit(rev):
    return subprocess.run(["git", "cat-file", "-e", rev + "^{commit}"], cwd=REPO_ROOT, stderr=subprocess.DEVNULL).returncode == 0


class UnusedTests(unittest.TestCase):
    PERK = "static func has_perk(db: Object, id: String) -> bool:\n\treturn true\n"

    def test_a_function_nothing_calls(self):
        self.assertEqual(hits({"game/story/wardens.gd": self.PERK}, "unused"), {"game/story/wardens.gd": ["has_perk"]})

    def test_called_by_name_by_text_or_from_a_scene(self):
        for path, text in (
            ("game/world/map_view.gd", 'func _ready() -> void:\n\tif Wardens.has_perk(DB, "lamp"): pass\n'),
            ("game/world/map_view.gd", 'func _ready() -> void:\n\tw.call("has_perk", DB)\n'),
            ("game/scenes/x.tscn", '[connection signal="pressed" from="A" to="." method="has_perk"]\n'),
            ("tools/check_x.gd", "func _init() -> void:\n\tprint(Wardens.has_perk(null))\n"),
        ):
            self.assertEqual(hits({"game/story/wardens.gd": self.PERK, path: text}, "unused"), {}, msg=text)

    def test_a_comment_calls_nothing(self):
        text = self.PERK + '# has_perk() is for the lamp\nvar a := "#has"  # has_perk\n'
        self.assertEqual(hits({"game/story/wardens.gd": text}, "unused"), {"game/story/wardens.gd": ["has_perk"]})

    def test_the_engine_and_a_test_may_be_the_only_caller(self):
        self.assertEqual(hits({"game/a.gd": "func _ready() -> void:\n\tpass\nfunc glow_for_test() -> int:\n\treturn 1\n"}, "unused"), {})

    def test_a_test_is_no_caller(self):
        self.assertFalse(cnm.in_scope("game/tests/wardens_test.gd"))
        self.assertTrue(cnm.in_scope("tools/pbf_spike.gd"))
        self.assertTrue(cnm.in_scope("game/story/wardens.gd"))

    def test_a_python_tool_that_lists_a_name_is_no_caller(self):
        """check_place_neutral.py names list_dc_interior_paths(), which only tests call."""
        self.assertFalse(cnm.in_scope("tools/check_place_neutral.py"))
        self.assertFalse(cnm.in_scope("tools/grid.py"))


# --- boxes ---
class BoxTests(unittest.TestCase):
    def test_plain_boxes_in_code_and_in_a_scene(self):
        files = {
            "game/scenes/home_hub.tscn": '[node name="A" type="Button" parent="."]\n[node name="B" type="Control" parent="."]\n',
            "game/ui/list.gd": "var l := Label.new()\nvar s := StyleBoxFlat.new()\n# Label.new()\nvar t := TextureRect.new()\n",
        }
        self.assertEqual(hits(files, "boxes"), {"game/scenes/home_hub.tscn": ["Button"], "game/ui/list.gd": ["Label", "StyleBoxFlat"]})

    def test_the_kits_may(self):
        self.assertEqual(hits({"game/ui/screen_kit.gd": "var l := Label.new()\n", "game/ui/map_plate.gd": "var l := Label.new()\n"}, "boxes"), {})


# --- words ---
class WordsTests(unittest.TestCase):
    def test_a_sentence_in_a_quest_or_the_story(self):
        said = 'var l := ["Return after nightfall for this trial."]\n'
        self.assertEqual(hits({"game/story/wardens.gd": said}, "words"), {"game/story/wardens.gd": ['"Return after nightfall for this trial."']})
        self.assertEqual(hits({"game/ui/bag.gd": said}, "words"), {})

    def test_what_only_a_builder_reads(self):
        text = 'func _ready() -> void:\n\tpush_error("This quest file has no steps at all.")\n\tvar id := "quest_giver_done"\n'
        self.assertEqual(hits({"game/quests/quest_engine.gd": text}, "words"), {})


# --- all rules ---
class ExceptionTests(unittest.TestCase):
    def line(self, note):
        return {"game/a.gd": "func lonely() -> void:  # %s\n\tpass\n" % note}

    def test_an_exception_needs_a_reason_a_day_and_a_decision(self):
        self.assertEqual(hits(self.line("allowed: Item 300 calls it; until 2027-02-28; Decision 190"), "unused"), {})
        for note in (
            "allowed: Item 300 calls it",
            "allowed: Item 300 calls it; until 2027-02-28",
            "allowed: ; until 2027-02-28; Decision 190",
            "allowed: Item 300 calls it; until 2027-01-14; Decision 190",
            "allowed: Item 300 calls it; until 2027-02-31; Decision 190",
        ):
            self.assertEqual(hits(self.line(note), "unused"), {"game/a.gd": ["lonely"]}, msg=note)


class BaselineTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        os.makedirs(os.path.join(self.tmp.name, "game"))
        os.makedirs(os.path.join(self.tmp.name, "tools"))
        self.rows(["old_one", "older_one"])

    def rows(self, unused):
        with open(os.path.join(self.tmp.name, cnm.BASELINE), "w", encoding="utf-8") as fh:
            json.dump({"about": "x", **{r: ({} if r != "unused" else unused) for r in cnm.RULES}}, fh)

    def game(self, *names, folder="game"):
        with open(os.path.join(self.tmp.name, folder, "a.gd"), "w", encoding="utf-8") as fh:
            fh.write("".join("func %s() -> void:\n\tpass\n" % n for n in names))

    def test_what_was_there_may_stay_and_a_new_one_may_not(self):
        self.game("old_one", "older_one")
        self.assertEqual(run("--root", self.tmp.name)[0], 0)
        self.game("old_one", "older_one", "new_one")
        code, out = run("--root", self.tmp.name)
        self.assertEqual(code, 1)
        self.assertIn("game/a.gd:5 new_one()", out)
        self.assertNotIn("old_one", out)

    def test_the_baseline_only_falls(self):
        self.game("old_one")
        code, out = run("--root", self.tmp.name)
        self.assertEqual(code, 1)
        self.assertIn("--tighten", out)
        self.assertEqual(run("--root", self.tmp.name, "--tighten")[0], 0)
        self.assertEqual(run("--root", self.tmp.name)[0], 0)
        self.game("old_one", "older_one")
        self.assertEqual(run("--root", self.tmp.name, "--tighten")[0], 1, "it must never take a new one in")
        self.assertEqual(run("--root", self.tmp.name)[0], 1)


class RealMistakeTests(unittest.TestCase):
    """The commits that made these mistakes, each against the one before it; and two that made none."""

    def against_parent(self, rev):
        if not has_commit(rev) or not has_commit(rev + "~1"):
            self.skipTest("%s is not in this clone" % rev)
        return run("--rev", rev, "--against", rev + "~1")

    def test_perks_and_a_battle_nobody_can_meet(self):
        code, out = self.against_parent("eccd801")
        self.assertEqual(code, 1)
        for name in ("has_perk()", "build_echo_battle_payload()"):
            self.assertIn(name, out)

    def test_six_plain_boxes_on_the_old_home(self):
        code, out = self.against_parent("64830a8")
        self.assertEqual(code, 1)
        self.assertIn("boxes game/scenes/home_hub.tscn has 19, and had 13", out)

    def test_the_story_spoke_from_its_code(self):
        code, out = self.against_parent("eccd801")
        self.assertEqual(code, 1)
        self.assertIn("words game/story/echo.gd has 2, and had 0", out)

    def test_a_clean_change_passes(self):
        for rev in ("1d99ee4", "e8a81a1"):
            code, out = self.against_parent(rev)
            self.assertEqual(code, 0, msg=out)

    def test_the_game_today(self):
        code, out = run()
        self.assertEqual(code, 0, msg=out)


if __name__ == "__main__":
    unittest.main()
