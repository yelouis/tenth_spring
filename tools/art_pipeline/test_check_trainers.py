#!/usr/bin/env python3
"""Unit tests for tools/art_pipeline/check_trainers.py (Item 232 / M305, Decision 157).

Standard library only (runs on CI without Pillow or numpy).
"""
from __future__ import annotations

import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import art_lib as al  # noqa: E402
import check_trainers as ct  # noqa: E402

ROW = {
    "id": "t_guard",
    "name": "Test Guard",
    "city": "test-city",
    "crew": "seawall",
    "main": "#204870",
    "mark": "#f07018",
    "skin": "#cc9468",
}

# Exact 15-bit GBA colours matching ROW (none near-black, none magenta)
COL_MAIN = al.to_gba(al.hexc(ROW["main"])) + (255,)
COL_MARK = al.to_gba(al.hexc(ROW["mark"])) + (255,)
COL_SKIN = al.to_gba(al.hexc(ROW["skin"])) + (255,)
COL_HAIR = al.to_gba((66, 74, 90)) + (255,)
COL_BOOT = al.to_gba((74, 57, 49)) + (255,)
COL_EYE = ct.EYE + (255,)
TRANSPARENT = (0, 0, 0, 0)


def _fill_rect(im: al.Image, x0: int, y0: int, x1: int, y1: int, rgba) -> None:
    for y in range(y0, y1):
        for x in range(x0, x1):
            im.set(x, y, rgba)


def _make_good_battle() -> al.Image:
    """64x64 battle portrait that passes every check in check_trainers.check_battle()."""
    im = al.Image(64, 64)
    # Bounding box: x=18..45 (wide=28), y=5..62 (tall=58, feet end on row 62 -> box[3]=63).
    # Head slice (top 36% = 21 rows, y=5..25): hair + skin face + two dark eyes.
    _fill_rect(im, 20, 5, 44, 11, COL_HAIR)
    _fill_rect(im, 20, 11, 44, 23, COL_SKIN)
    im.set(27, 16, COL_EYE)
    im.set(36, 16, COL_EYE)
    # Torso: crew main coat + crew mark vest.
    _fill_rect(im, 18, 23, 46, 53, COL_MAIN)
    _fill_rect(im, 22, 30, 42, 40, COL_MARK)
    # Boots reaching row 62.
    _fill_rect(im, 20, 53, 30, 63, COL_BOOT)
    _fill_rect(im, 34, 53, 44, 63, COL_BOOT)
    return im


def _make_good_street() -> al.Image:
    """48x32 three-view street figure (front, back, side facing left) that passes every check."""
    im = al.Image(48, 32)
    for n in range(3):
        ox = 16 * n
        # Each frame: x=2..13 (w=12), y=11..30 (h=20, feet end on row 30 -> box[3]=31).
        if n == 0:
            # Front: hair top & sides, skin face, pair of dark eyes at x=5 and x=10.
            _fill_rect(im, ox + 2, 11, ox + 14, 14, COL_HAIR)
            _fill_rect(im, ox + 2, 14, ox + 14, 21, COL_HAIR)
            _fill_rect(im, ox + 3, 14, ox + 13, 21, COL_SKIN)
            im.set(ox + 5, 16, COL_EYE)
            im.set(ox + 10, 16, COL_EYE)
        elif n == 1:
            # Back: solid hair, no face.
            _fill_rect(im, ox + 2, 11, ox + 14, 21, COL_HAIR)
        else:
            # Side facing LEFT: face skin on left half (x=2..6), hair on right half (x=7..13).
            _fill_rect(im, ox + 2, 11, ox + 14, 14, COL_HAIR)
            _fill_rect(im, ox + 2, 14, ox + 7, 21, COL_SKIN)
            _fill_rect(im, ox + 7, 14, ox + 14, 21, COL_HAIR)
        # Torso & boots shared across all 3 views.
        _fill_rect(im, ox + 2, 21, ox + 14, 28, COL_MAIN)
        _fill_rect(im, ox + 4, 24, ox + 12, 27, COL_MARK)
        _fill_rect(im, ox + 3, 28, ox + 7, 31, COL_BOOT)
        _fill_rect(im, ox + 9, 28, ox + 13, 31, COL_BOOT)
    return im


class CheckTrainersTests(unittest.TestCase):
    def test_passing_pictures_and_cli_ok(self) -> None:
        battle = _make_good_battle()
        street = _make_good_street()
        self.assertEqual(ct.check_battle(battle, ROW), [])
        self.assertEqual(ct.check_street(street, ROW), [])

        with tempfile.TemporaryDirectory() as td:
            tj = os.path.join(td, "trainers.json")
            with open(tj, "w", encoding="utf-8") as f:
                json.dump({"battle_size": 64, "trainers": [ROW]}, f)
            al.write_png(os.path.join(td, "t_guard_battle.png"), battle)
            al.write_png(os.path.join(td, "t_guard_street.png"), street)
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = ct.main([tj, td])
            out = buf.getvalue()
            self.assertEqual(rc, 0, out)
            self.assertIn("OK   t_guard_battle.png", out)
            self.assertIn("OK   t_guard_street.png", out)
            self.assertIn("[TRAINERS OK] 0 picture(s) to redo", out)

    def test_fault_16_colours(self) -> None:
        battle = _make_good_battle()
        # Existing 6 colours; paint 10 distinct valid 15-bit colours (none near-black or magenta) -> 16 colours total.
        extra = [
            al.to_gba((60, 120, 60)),
            al.to_gba((80, 140, 80)),
            al.to_gba((100, 160, 100)),
            al.to_gba((120, 180, 120)),
            al.to_gba((140, 200, 140)),
            al.to_gba((160, 220, 160)),
            al.to_gba((60, 160, 180)),
            al.to_gba((80, 180, 200)),
            al.to_gba((100, 200, 220)),
            al.to_gba((180, 180, 90)),
        ]
        for idx, c in enumerate(extra):
            battle.set(20 + idx, 54, c + (255,))
        bad = ct.check_battle(battle, ROW)
        self.assertTrue(any("16 colours, at most 15" in b for b in bad), bad)

        street = _make_good_street()
        for idx, c in enumerate(extra):
            street.set(18 + idx, 22, c + (255,))
        bad_s = ct.check_street(street, ROW)
        self.assertTrue(any("16 colours, at most 15" in b for b in bad_s), bad_s)

    def test_fault_half_transparent_pixel(self) -> None:
        battle = _make_good_battle()
        battle.set(20, 25, COL_MAIN[:3] + (128,))
        bad = ct.check_battle(battle, ROW)
        self.assertTrue(any("half-see-through pixels" in b for b in bad), bad)

        street = _make_good_street()
        street.set(4, 22, COL_MAIN[:3] + (120,))
        bad_s = ct.check_street(street, ROW)
        self.assertTrue(any("half-see-through pixels" in b for b in bad_s), bad_s)

    def test_fault_non_15bit_colour(self) -> None:
        battle = _make_good_battle()
        battle.set(25, 25, (34, 75, 116, 255))  # not equal to to_gba
        bad = ct.check_battle(battle, ROW)
        self.assertTrue(any("a colour that isn't 15-bit" in b for b in bad), bad)

    def test_fault_magenta_pixel(self) -> None:
        battle = _make_good_battle()
        battle.set(25, 25, al.to_gba((255, 0, 255)) + (255,))
        bad = ct.check_battle(battle, ROW)
        self.assertTrue(any("magenta left over from the background" in b for b in bad), bad)

        street = _make_good_street()
        street.set(4, 22, al.to_gba((255, 0, 255)) + (255,))
        bad_s = ct.check_street(street, ROW)
        self.assertTrue(any("magenta left over from the background" in b for b in bad_s), bad_s)

    def test_fault_near_black_lines(self) -> None:
        near_black = al.to_gba((8, 8, 8)) + (255,)
        battle = _make_good_battle()
        _fill_rect(battle, 18, 23, 20, 50, near_black)  # > 2% of figure pixels
        bad = ct.check_battle(battle, ROW)
        self.assertTrue(any("near-black pixels" in b for b in bad), bad)

        street = _make_good_street()
        _fill_rect(street, 2, 21, 5, 28, near_black)  # > 2% of figure pixels
        bad_s = ct.check_street(street, ROW)
        self.assertTrue(any("near-black pixels" in b for b in bad_s), bad_s)

    def test_fault_feet_one_row_up(self) -> None:
        battle = _make_good_battle()
        shifted_b = al.Image(64, 64)
        for y in range(1, 64):
            for x in range(64):
                shifted_b.set(x, y - 1, battle.get(x, y))
        bad_b = ct.check_battle(shifted_b, ROW)
        self.assertTrue(any("the feet end on row 61, want 62" in b for b in bad_b), bad_b)

        street = _make_good_street()
        shifted_s = al.Image(48, 32)
        for y in range(1, 32):
            for x in range(48):
                shifted_s.set(x, y - 1, street.get(x, y))
        bad_s = ct.check_street(shifted_s, ROW)
        self.assertTrue(any("street front: the feet end on row 29, want 30" in b for b in bad_s), bad_s)

    def test_fault_no_eyes(self) -> None:
        street = _make_good_street()
        street.set(5, 16, COL_SKIN)
        street.set(10, 16, COL_SKIN)
        bad = ct.check_street(street, ROW)
        self.assertTrue(any("street front: no pair of dark eyes" in b for b in bad), bad)

    def test_fault_face_on_back(self) -> None:
        street = _make_good_street()
        # Paint skin + dark eye mark onto the back-of-head frame (x=16..31).
        _fill_rect(street, 19, 14, 29, 20, COL_SKIN)
        street.set(22, 16, COL_EYE)
        bad = ct.check_street(street, ROW)
        self.assertTrue(any("street back: a face on the back of the head" in b for b in bad), bad)

    def test_fault_side_view_turned_right(self) -> None:
        street = _make_good_street()
        # Put skin on the RIGHT half of the side-view head (x=32+9..32+13) and hair on left (x=32+2..32+8).
        _fill_rect(street, 34, 14, 41, 21, COL_HAIR)
        _fill_rect(street, 41, 14, 46, 21, COL_SKIN)
        bad = ct.check_street(street, ROW)
        self.assertTrue(any("street side: it faces right; convert it again with --mirror-side" in b for b in bad), bad)

    def test_fault_crew_colour_gone(self) -> None:
        # Remove crew main colour on battle portrait
        b_no_main = _make_good_battle()
        _fill_rect(b_no_main, 18, 23, 46, 53, COL_BOOT)
        _fill_rect(b_no_main, 22, 30, 42, 40, COL_MARK)
        bad_m = ct.check_battle(b_no_main, ROW)
        self.assertTrue(any("battle: the main colour #204870 covers" in b for b in bad_m), bad_m)

        # Remove crew mark colour on battle portrait
        b_no_mark = _make_good_battle()
        _fill_rect(b_no_mark, 22, 30, 42, 40, COL_MAIN)
        bad_k = ct.check_battle(b_no_mark, ROW)
        self.assertTrue(any("battle: the mark colour #f07018 covers" in b for b in bad_k), bad_k)

        # Remove crew mark colour on street figure
        s_no_mark = _make_good_street()
        _fill_rect(s_no_mark, 4, 24, 12, 27, COL_MAIN)
        bad_sk = ct.check_street(s_no_mark, ROW)
        self.assertTrue(any("street: the mark colour #f07018 covers" in b for b in bad_sk), bad_sk)

    def test_fault_wrong_skin(self) -> None:
        # Replace tan-brown skin (#cc9468, L~65) with very pale cream skin (#f4e6d0, L~92 -> diff > 15)
        pale_skin = al.to_gba((244, 230, 208)) + (255,)
        battle = _make_good_battle()
        _fill_rect(battle, 20, 11, 44, 23, pale_skin)
        battle.set(27, 16, COL_EYE)
        battle.set(36, 16, COL_EYE)
        bad_b = ct.check_battle(battle, ROW)
        self.assertTrue(any("battle: skin covers" in b for b in bad_b), bad_b)

        street = _make_good_street()
        _fill_rect(street, 3, 14, 13, 21, pale_skin)
        street.set(5, 16, COL_EYE)
        street.set(10, 16, COL_EYE)
        bad_s = ct.check_street(street, ROW)
        self.assertTrue(any("street: skin covers" in b for b in bad_s), bad_s)

    def test_fault_wrong_size_and_missing_cli(self) -> None:
        self.assertIn("battle: 32x32, want 64x64", ct.check_battle(al.Image(32, 32), ROW))
        self.assertIn("street: 16x32, want 48x32", ct.check_street(al.Image(16, 32), ROW))

        with tempfile.TemporaryDirectory() as td:
            tj = os.path.join(td, "trainers.json")
            with open(tj, "w", encoding="utf-8") as f:
                json.dump({"battle_size": 64, "trainers": [ROW]}, f)
            al.write_png(os.path.join(td, "t_guard_street.png"), _make_good_street())
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = ct.main([tj, td])
            out = buf.getvalue()
            self.assertEqual(rc, 1, out)
            self.assertIn("MISSING t_guard_battle.png", out)
            self.assertIn("[TRAINERS FAIL] 1 picture(s) to redo", out)


if __name__ == "__main__":
    unittest.main()
