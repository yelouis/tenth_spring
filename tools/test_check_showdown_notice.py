#!/usr/bin/env python3
"""Unit tests for tools/check_showdown_notice.py (F167).

Uses made-up file contents, plus the real past miss: game/battle/battle_random.gd
as it stood at 5c27fa1, citing Showdown's PRNG without the MIT notice.
"""

import os
import subprocess
import sys
import tempfile
import unittest

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(TOOLS_DIR)
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import check_showdown_notice as csn  # noqa: E402

NOTICE = csn.NOTICE
TRANSLATED_BODY = "extends RefCounted\n\n# Gen 8 order from sim/battle.ts:2940-2944\nfunc turn() -> void:\n\tpass\n"

# The real past miss (F167): battle_random.gd's first lines and its citation, at 5c27fa1.
PAST_MISS_PATH = "game/battle/battle_random.gd"
PAST_MISS_COMMIT = "5c27fa1"
PAST_MISS_TEXT = (
    "extends RefCounted\n"
    "\n"
    "# Injected randomness seam with named draws (Decision 85 / §6.6).\n"
    "# Play uses SeededBattleRandom; parity and unit tests pass PolicyBattleRandom.\n"
    "\n"
    "\t# Standard Fisher-Yates shuffle matching Showdown sim/prng.ts\n"
)


def _git(cwd, *args):
    return subprocess.run(
        ["git"] + list(args), cwd=cwd,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )


class CheckTextTests(unittest.TestCase):
    def test_translation_without_notice_fails_and_names_the_fix(self):
        failure = csn.check_text("game/battle/turns.gd", TRANSLATED_BODY)
        self.assertIsNotNone(failure)
        self.assertIn("game/battle/turns.gd:3", failure)
        self.assertIn("sim/battle.ts", failure)
        self.assertIn(f"Add this as line 1: {NOTICE}", failure)

    def test_notice_on_line_one_passes(self):
        self.assertIsNone(csn.check_text("game/battle/turns.gd", NOTICE + "\n" + TRANSLATED_BODY))

    def test_notice_below_line_one_fails(self):
        text = "extends RefCounted\n" + NOTICE + "\n" + TRANSLATED_BODY
        self.assertIsNotNone(csn.check_text("game/battle/turns.gd", text))

    def test_notice_with_different_wording_fails(self):
        text = "# Translated from Showdown; see CREDITS.md.\n" + TRANSLATED_BODY
        self.assertIsNotNone(csn.check_text("game/battle/turns.gd", text))

    def test_data_folder_citations_count(self):
        text = "extends RefCounted\n# onModifyMove from data/abilities.ts:3476-3486\n"
        self.assertIsNotNone(csn.check_text("game/battle/abilities/batch_z.gd", text))
        text = "extends RefCounted\n# from data/mods/gen8/moves.ts:10\n"
        self.assertIsNotNone(csn.check_text("game/battle/effects/batch_z.gd", text))

    def test_python_notice_after_shebang_passes(self):
        text = "#!/usr/bin/env python3\n" + NOTICE + "\n# from sim/prng.ts:40\n"
        self.assertIsNone(csn.check_text("tools/translate_z.py", text))
        text = "#!/usr/bin/env python3\n# from sim/prng.ts:40\n"
        failure = csn.check_text("tools/translate_z.py", text)
        self.assertIn("Add this as line 2 (after the shebang)", failure)

    def test_naming_showdown_without_citing_its_source_passes(self):
        # As game/battle/field_effects.gd does: a mention, not a translation.
        text = "extends RefCounted\n# OFF in Showdown parity runs.\n"
        self.assertIsNone(csn.check_text("game/battle/field_effects.gd", text))

    def test_the_real_past_miss_fails(self):
        failure = csn.check_text(PAST_MISS_PATH, PAST_MISS_TEXT)
        self.assertIsNotNone(failure)
        self.assertIn("game/battle/battle_random.gd:6 cites Showdown's sim/prng.ts", failure)
        self.assertIn("line 1 is 'extends RefCounted'", failure)


class ScopeTests(unittest.TestCase):
    def test_scope(self):
        self.assertTrue(csn.is_in_scope("game/battle/damage.gd"))
        self.assertTrue(csn.is_in_scope("tools/translate_z.py"))
        self.assertFalse(csn.is_in_scope("game/tests/battle_side_test.gd"))
        self.assertFalse(csn.is_in_scope("tools/test_grid.py"))
        self.assertFalse(csn.is_in_scope("tools/check_showdown_notice.py"))
        self.assertFalse(csn.is_in_scope("docs/implementation_plan_battle_engine.md"))
        self.assertFalse(csn.is_in_scope("game/data/moves.json"))


class GitModeTests(unittest.TestCase):
    def test_staged_mode_checks_what_the_commit_would_hold(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(_git(tmp, "init", "-q").returncode, 0)
            path = os.path.join(tmp, "game", "battle")
            os.makedirs(path)
            target = os.path.join(path, "turns.gd")
            with open(target, "w", encoding="utf-8") as fh:
                fh.write(TRANSLATED_BODY)
            _git(tmp, "add", "game/battle/turns.gd")
            translated, failures = csn.run(tmp, staged=True)
            self.assertEqual((translated, len(failures)), (1, 1))
            # Fixing the working copy without staging it still fails: the commit holds the index.
            with open(target, "w", encoding="utf-8") as fh:
                fh.write(NOTICE + "\n" + TRANSLATED_BODY)
            self.assertEqual(len(csn.run(tmp, staged=True)[1]), 1)
            _git(tmp, "add", "game/battle/turns.gd")
            self.assertEqual(csn.run(tmp, staged=True), (1, []))

    def test_rev_mode_on_the_real_past_miss(self):
        if _git(REPO_ROOT, "cat-file", "-e", f"{PAST_MISS_COMMIT}^{{commit}}").returncode != 0:
            self.skipTest(f"{PAST_MISS_COMMIT} is not in this clone")
        translated, failures = csn.run(REPO_ROOT, rev=PAST_MISS_COMMIT)
        self.assertGreaterEqual(translated, 28)
        self.assertEqual(len(failures), 1, failures)
        self.assertIn("game/battle/battle_random.gd:362 cites Showdown's sim/prng.ts", failures[0])


if __name__ == "__main__":
    unittest.main(verbosity=2)
