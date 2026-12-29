#!/usr/bin/env python3
"""Unit tests for tools/art_pipeline/check_trainers.py (Item 232, rewritten in round 33).

Standard library only (runs on CI without Pillow or numpy). One good battle picture and one good street picture pass;
then one fault at a time is painted in, and the checker must name it.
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

ROW = {"id": "t_guard", "name": "Test Guard", "city": "test-city", "crew": "seawall", "main": "#204870", "mark": "#f07018", "skin": "#cc9468"}


def gba(c):
    return al.to_gba(c) + (255,)


MAIN, MARK, SKIN = (gba(al.hexc(ROW[k])) for k in ("main", "mark", "skin"))
HAIR, BOOT, WHITE, INK, MAGENTA = gba((66, 74, 90)), gba((74, 57, 49)), gba((248, 248, 248)), gba((16, 16, 24)), gba((255, 0, 255))
CLEAR = (0, 0, 0, 0)


def fill(im, x0, y0, x1, y1, c) -> None:
    for y in range(y0, y1):
        for x in range(x0, x1):
            im.set(x, y, c)


def ink_edge(im) -> None:
    """A dark line on the right and lower edge, as the games' own trainers have."""
    edge = [(x, y) for y in range(im.h) for x in range(im.w)
            if im.alpha(x, y) and (x + 1 == im.w or not im.alpha(x + 1, y) or y + 1 == im.h or not im.alpha(x, y + 1))]
    for x, y in edge:
        im.set(x, y, INK)


def good_battle(line: bool = True) -> al.Image:
    """64 x 64: hair, a face with two eyes (white outside, iris inside), a coat in the crew's colour, a vest in its second, boots on row 62."""
    im = al.Image(64, 64)
    fill(im, 20, 5, 44, 11, HAIR)
    fill(im, 20, 11, 44, 23, SKIN)
    for x, c in ((27, WHITE), (28, INK), (34, INK), (35, WHITE)):
        im.set(x, 16, c)
    fill(im, 18, 23, 46, 53, MAIN)
    fill(im, 22, 30, 42, 40, MARK)
    fill(im, 20, 53, 30, 63, BOOT)
    fill(im, 34, 53, 44, 63, BOOT)
    if line:
        ink_edge(im)
    return im


def good_street() -> al.Image:
    """48 x 32: the front with two dark eyes on row 18, the back with none, the side facing left; feet on row 30."""
    im = al.Image(48, 32)
    for n in range(3):
        ox = 16 * n
        fill(im, ox + 2, 11, ox + 14, 21, HAIR)
        if n == 0:
            fill(im, ox + 4, 14, ox + 12, 21, SKIN)
            im.set(ox + 6, 18, INK)
            im.set(ox + 9, 18, INK)
        elif n == 2:
            fill(im, ox + 2, 14, ox + 7, 21, SKIN)
        fill(im, ox + 2, 21, ox + 14, 28, MAIN)
        fill(im, ox + 4, 24, ox + 12, 27, MARK)
        fill(im, ox + 3, 28, ox + 7, 31, BOOT)
        fill(im, ox + 9, 28, ox + 13, 31, BOOT)
    return im


def moved(im, dx: int, dy: int) -> al.Image:
    out = al.Image(im.w, im.h)
    for y in range(im.h):
        for x in range(im.w):
            if im.alpha(x, y) and 0 <= x + dx < im.w and 0 <= y + dy < im.h:
                out.set(x + dx, y + dy, im.get(x, y))
    return out


class CheckTrainersTests(unittest.TestCase):
    def says(self, bad, words) -> None:
        self.assertTrue(any(words in b for b in bad), f"wanted '{words}', got {bad}")

    def run_cli(self, battle, street):
        with tempfile.TemporaryDirectory() as td:
            tj = os.path.join(td, "trainers.json")
            with open(tj, "w", encoding="utf-8") as f:
                json.dump({"battle_size": 64, "trainers": [ROW]}, f)
            for kind, im in (("battle", battle), ("street", street)):
                if im is not None:
                    al.write_png(os.path.join(td, f"t_guard_{kind}.png"), im)
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc = ct.main([tj, td])
            return rc, buf.getvalue()

    def test_good_pictures_pass(self) -> None:
        self.assertEqual(ct.check_battle(good_battle(), ROW), [])
        self.assertEqual(ct.check_street(good_street(), ROW), [])
        rc, out = self.run_cli(good_battle(), good_street())
        self.assertEqual(rc, 0, out)
        self.assertIn("[TRAINERS OK] 0 picture(s) to redo", out)

    def test_missing_picture_and_wrong_size(self) -> None:
        rc, out = self.run_cli(None, good_street())
        self.assertEqual(rc, 1, out)
        self.assertIn("MISSING t_guard_battle.png", out)
        self.says(ct.check_battle(al.Image(32, 32), ROW), "battle: 32x32, want 64x64")
        self.says(ct.check_street(al.Image(16, 32), ROW), "street: 16x32, want 48x32")
        self.says(ct.check_battle(al.Image(64, 64), ROW), "battle: empty")

    def test_colours_a_gba_picture_cannot_hold(self) -> None:
        for good, check, spot in ((good_battle, ct.check_battle, (25, 45)), (good_street, ct.check_street, (4, 22))):
            im = good()
            for n in range(16):
                im.set(spot[0] + n % 8, spot[1] + n // 8, gba((60 + 8 * n, 120, 60)))
            self.says(check(im, ROW), "colours, at most 15")
            for c, words in (((34, 75, 116, 255), "isn't 15-bit"), (MAIN[:3] + (128,), "half-see-through"), (MAGENTA, "magenta left over")):
                im = good()
                im.set(spot[0], spot[1], c)
                self.says(check(im, ROW), words)

    def test_no_dark_line(self) -> None:
        """Round 32's twenty pictures had none, because this checker used to forbid it (F223)."""
        self.says(ct.check_battle(good_battle(line=False), ROW), "a dark line on")

    def test_no_clear_face(self) -> None:
        im = good_battle()
        fill(im, 26, 16, 38, 17, SKIN)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")
        im = good_battle()                                  # two dots without a white: a face from afar, a smudge up close
        for x in (27, 35):
            im.set(x, 16, SKIN)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")
        im = good_street()
        fill(im, 5, 18, 11, 19, SKIN)
        self.says(ct.check_street(im, ROW), "street front: no pair of clear eyes")

    def test_a_stare_to_one_side(self) -> None:
        """All twenty of the second set had the white on the same side of both eyes, and it was turned down (Decision 171)."""
        im = good_battle()
        for x, c in ((27, WHITE), (28, INK), (34, WHITE), (35, INK)):
            im.set(x, 16, c)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")
        im = good_battle()
        im.set(29, 16, WHITE)
        im.set(33, 16, WHITE)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")

    def test_a_tilted_head(self) -> None:
        """One eye may stand up to two rows higher than the other, never three (Decision 180)."""
        for up, good in ((1, True), (2, True), (3, False)):
            im = good_battle()
            fill(im, 34, 16, 36, 17, SKIN)
            im.set(34, 16 - up, INK)
            im.set(35, 16 - up, WHITE)
            bad = ct.check_battle(im, ROW)
            self.assertEqual(bad == [], good, bad)

    def test_a_face_from_the_side(self) -> None:
        """One clear eye is enough only for the people whose row says so, and a dot without a white is never one."""
        im = good_battle()
        fill(im, 34, 16, 36, 17, SKIN)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")
        self.assertEqual(ct.check_battle(im, dict(ROW, eyes=1)), [])
        im.set(27, 16, SKIN)
        self.says(ct.check_battle(im, dict(ROW, eyes=1)), "battle: no clear eye")

    def test_two_people_in_one_pose(self) -> None:
        """A squat shape beside a tall one is fine; the same stance twice is not (Decision 180)."""
        wide = al.Image(64, 64)
        fill(wide, 4, 33, 60, 63, MAIN)
        self.assertEqual(ct.check_set({"a": good_battle(), "b": wide}), [])
        self.says(ct.check_set({"a": good_battle(), "b": moved(good_battle(), 6, 0), "c": wide}), "a and b share 1.00 of their outline")
        self.assertEqual(ct.check_set({"a": good_battle()}), [])

    def test_a_coloured_iris_needs_a_lash(self) -> None:
        blue = gba((56, 88, 152))
        im = good_battle()
        for x in (28, 34):
            im.set(x, 16, blue)
        self.says(ct.check_battle(im, ROW), "battle: no pair of clear eyes")
        for x in (27, 28, 34, 35):
            im.set(x, 15, INK)
        self.assertEqual(ct.check_battle(im, ROW), [])

    def test_eyes_too_high_on_the_street(self) -> None:
        im = good_street()
        fill(im, 5, 18, 11, 19, SKIN)
        im.set(6, 15, INK)
        im.set(9, 15, INK)
        self.says(ct.check_street(im, ROW), "street front: no pair of clear eyes")

    def test_a_face_on_the_back_of_the_head(self) -> None:
        im = good_street()
        fill(im, 20, 14, 28, 21, SKIN)
        im.set(22, 18, INK)
        im.set(25, 18, INK)
        self.says(ct.check_street(im, ROW), "street back: a face on the back of the head")

    def test_the_side_view_turned_round(self) -> None:
        im = good_street()
        fill(im, 34, 14, 41, 21, HAIR)
        fill(im, 41, 14, 46, 21, SKIN)
        self.says(ct.check_street(im, ROW), "street side: it faces right")

    def test_wrong_skin(self) -> None:
        pale = gba((244, 230, 208))
        for good, check in ((good_battle, ct.check_battle), (good_street, ct.check_street)):
            im = good()
            for y in range(im.h):
                for x in range(im.w):
                    if im.get(x, y) == SKIN:
                        im.set(x, y, pale)
            self.assertNotEqual(check(im, ROW), [], "another person's skin must not pass")

    def test_size_and_feet(self) -> None:
        self.says(ct.check_battle(moved(good_battle(), 0, -1), ROW), "the feet end on row 61, want 62")
        self.says(ct.check_street(moved(good_street(), 0, -1), ROW), "street front: the feet end on row 29, want 30")
        im = good_battle()
        fill(im, 0, 0, 64, 16, CLEAR)
        self.says(ct.check_battle(im, ROW), "rows tall")

    def test_crew_colours(self) -> None:
        im = good_battle()
        fill(im, 18, 23, 45, 52, BOOT)
        fill(im, 22, 30, 42, 40, MARK)
        self.says(ct.check_battle(im, ROW), "battle: the main colour #204870 covers")
        im = good_battle()
        fill(im, 22, 30, 42, 40, MAIN)
        self.says(ct.check_battle(im, ROW), "battle: the mark colour #f07018 covers")
        im = good_street()
        for n in range(3):
            fill(im, 16 * n + 4, 24, 16 * n + 12, 27, MAIN)
        self.says(ct.check_street(im, ROW), "street: the mark colour #f07018 covers")


if __name__ == "__main__":
    unittest.main()
