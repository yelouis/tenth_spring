#!/usr/bin/env python3
"""Unit tests for tools/check_story_talk.py covering all 7 checks using made-up names only."""

import json
import os
import subprocess
import sys
import tempfile
import unittest

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import check_story_talk as cst  # noqa: E402

# Strictly made-up fixture lists (no real story or species names).
FAKE_RESERVED = ("Zorba", "Lúciax", "Bramok", "Kaelen")
FAKE_EXEMPT = frozenset(("Bramok Vane",))
FAKE_RENAMES = (
    ("p_one", "Old Borin", "Orderly Kestrel"),
    ("p_two", "Gate Guard Mavin", "Caretaker Orlo"),
)
FAKE_OLD_MULTI = ("Old Borin", "Gate Guard Mavin")
FAKE_REVEALS = {"main_alpha.json": "the lantern stayed lit"}


def _read_json(path: str):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def _write_json(path: str, payload) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)


def _build_valid_fixture(root: str):
    data_dir = os.path.join(root, "data")
    tests_dir = os.path.join(root, "tests")
    os.makedirs(tests_dir, exist_ok=True)

    _write_json(
        os.path.join(data_dir, "caricature", "washington-dc", "camp.json"),
        {
            "people": [
                {
                    "id": "p_one",
                    "name": "Orderly Kestrel",
                    "sprite": "healer",
                    "lines": ["Cots stay dry under the awning.", "Rest here before dark."],
                },
                {
                    "id": "p_two",
                    "name": "Caretaker Orlo",
                    "sprite": "town_man",
                    "lines": ["The fog stops at the bridge.", "Carry dry chalk."],
                },
                {
                    "id": "p_exempt",
                    "name": "Bramok Vane",
                    "sprite": "elder_man",
                    "lines": ["These cobblestones stay swept.", "Walk before dusk."],
                },
            ]
        },
    )
    _write_json(
        os.path.join(data_dir, "interiors", "washington-dc", "hall.json"),
        {
            "floors": [
                {
                    "floor_id": "1F",
                    "npcs": [
                        {
                            "id": "npc_hall_one",
                            "name": "Fennel the Weaver",
                            "role": "talk",
                            "text": ["Every spool is dry.", "Pokémon stay warm indoors."],
                        }
                    ],
                }
            ]
        },
    )
    _write_json(
        os.path.join(data_dir, "quests", "washington-dc", "main_alpha.json"),
        {
            "id": "q_main_alpha",
            "kind": "main",
            "start_lines": ["All winter, the lantern stayed lit.", "Keep walking the ridge."],
            "steps": [
                {
                    "trigger": "trainer_battle",
                    "npc_id": "npc_q_challenger",
                    "npc_name": "Keeper Torven",
                    "at": [4, 4],
                    "sprite": "ranger",
                    "intro_lines": ["Show me steady footwork."],
                },
                {
                    # Existing map person referenced in a quest must not be double-counted.
                    "trigger": "talk_npc",
                    "npc_id": "p_exempt",
                    "npc_name": "Bramok Vane",
                    "at": [3, 3],
                    "sprite": "elder_man",
                    "advance_lines": ["Well met at the square."],
                },
            ],
        },
    )
    _write_json(
        os.path.join(data_dir, "quests", "washington-dc", "camp_growth.json"),
        {
            "stages": [
                {
                    "stage": 1,
                    "npc": {
                        "id": "npc_stage_one",
                        "name": "Scout Vesper",
                        "at": [2, 2],
                        "sprite": "scout",
                        "first_lines": ["More lanterns along the road now."],
                    },
                }
            ],
            "npc_overrides": [
                {
                    "npc_id": "p_one",
                    "min_stage": 1,
                    "lines": ["The awning holds three cots now.", "Safe roads ahead."],
                }
            ],
        },
    )
    with open(os.path.join(tests_dir, "sample_test.gd"), "w", encoding="utf-8") as tf:
        tf.write("# Clean test file mentioning Orderly Kestrel only.\n")
    return data_dir, tests_dir


def _run_fixture_check(data_dir: str, tests_dir: str):
    return cst.check_story_talk(
        data_dir,
        tests_dir,
        reserved_names=FAKE_RESERVED,
        exempt_full_names=FAKE_EXEMPT,
        renamed_people=FAKE_RENAMES,
        old_multi_word_names=FAKE_OLD_MULTI,
        reveal_phrases=FAKE_REVEALS,
    )


class TestCheckStoryTalk(unittest.TestCase):
    def test_helpers_first_name_and_edit_distance(self):
        self.assertEqual(cst.extract_first_name("Fennel the Weaver"), "Fennel")
        self.assertEqual(cst.extract_first_name("Gate Guard Orlo"), "Orlo")
        self.assertEqual(cst.extract_first_name("Old Scout Daxton"), "Daxton")
        self.assertEqual(cst.extract_first_name("Lock-Keeper Merrick"), "Merrick")
        self.assertEqual(cst.normalize_name("Lúciax"), "luciax")
        self.assertTrue(cst.is_within_one_edit("zorba", "zorbe"))
        self.assertTrue(cst.is_within_one_edit("orlo", "orlos"))
        self.assertTrue(cst.is_within_one_edit("orlo", "orl"))
        self.assertFalse(cst.is_within_one_edit("orlo", "kestrel"))

    def test_valid_fixture_passes_and_counts_without_double_counting_map_npc(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            fails, counts = _run_fixture_check(data_dir, tests_dir)
            self.assertEqual(fails, [])
            self.assertEqual(counts, {"people": 6, "quests": 1, "stage_lines": 1})

    def test_t_names_unique_duplicate_and_one_edit(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(camp)
            doc["people"].append(
                {"id": "p_dup", "name": "Porter Orlo", "sprite": "town_man", "lines": ["Hello."]}
            )
            doc["people"].append(
                {"id": "p_near", "name": "Fennal", "sprite": "town_man", "lines": ["Near edit."]}
            )
            _write_json(camp, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            joined = "\n".join(fails)
            self.assertIn("T-names-unique: duplicate", joined)
            self.assertIn("T-names-unique: one-letter-apart", joined)

    def test_t_names_reserved_exact_accent_and_one_edit(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(camp)
            doc["people"].append(
                {"id": "p_res1", "name": "Zorbe", "sprite": "town_man", "lines": ["One edit."]}
            )
            doc["people"].append(
                {"id": "p_res2", "name": "Luciax", "sprite": "town_man", "lines": ["Accent fold."]}
            )
            _write_json(camp, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            res_fails = [f for f in fails if "T-names-reserved" in f]
            self.assertEqual(len(res_fails), 2)

    def test_exempt_person_still_enforces_uniqueness(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(camp)
            doc["people"].append(
                {"id": "p_near_ex", "name": "Bramak", "sprite": "town_man", "lines": ["Too close."]}
            )
            _write_json(camp, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertTrue(any("T-names-unique" in f for f in fails))
            self.assertTrue(any("T-names-reserved" in f for f in fails))

    def test_t_warden(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            hall = os.path.join(data_dir, "interiors", "washington-dc", "hall.json")
            doc = _read_json(hall)
            doc["floors"][0]["npcs"][0]["name"] = "Warden Fennel"
            _write_json(hall, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertTrue(any("T-warden" in f for f in fails))

    def test_t_accent(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            hall = os.path.join(data_dir, "interiors", "washington-dc", "hall.json")
            doc = _read_json(hall)
            doc["floors"][0]["npcs"][0]["text"][1] = "Pokemon stay warm indoors."
            _write_json(hall, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertTrue(any("T-accent" in f for f in fails))

    def test_t_length_people_and_quests(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(camp)
            doc["people"][0]["lines"][0] = "x" * 121
            _write_json(camp, doc)
            qpath = os.path.join(data_dir, "quests", "washington-dc", "main_alpha.json")
            qdoc = _read_json(qpath)
            qdoc["start_lines"][1] = "y" * 121
            _write_json(qpath, qdoc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            len_fails = [f for f in fails if "T-length" in f]
            self.assertEqual(len(len_fails), 2)

    def test_t_length_indoor_field_kit_and_tool_line(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            hall = os.path.join(data_dir, "interiors", "washington-dc", "hall.json")
            doc = _read_json(hall)
            doc["floors"][0]["npcs"][0]["field_kit_lines"] = ["k" * 121]
            doc["floors"][0]["npcs"][0]["tool_line"] = "t" * 121
            _write_json(hall, doc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            len_fails = [f for f in fails if "T-length" in f]
            self.assertEqual(len(len_fails), 2)
            self.assertTrue(any("field_kit_lines[0]" in f for f in len_fails))
            self.assertTrue(any(".tool_line " in f for f in len_fails))

    def test_t_reveal(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            qpath = os.path.join(data_dir, "quests", "washington-dc", "main_alpha.json")
            qdoc = _read_json(qpath)
            qdoc["start_lines"][0] = "The ridge stayed quiet all winter."
            _write_json(qpath, qdoc)
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertTrue(any("T-reveal" in f for f in fails))

    def test_t_old_names_by_id_and_in_tests(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(camp)
            doc["people"][0]["name"] = "Old Borin"
            _write_json(camp, doc)
            with open(os.path.join(tests_dir, "sample_test.gd"), "w", encoding="utf-8") as tf:
                tf.write("# Stale mention of Gate Guard Mavin\n")
            fails, _ = _run_fixture_check(data_dir, tests_dir)
            old_fails = [f for f in fails if "T-old-names" in f]
            self.assertGreaterEqual(len(old_fails), 3)

    def test_cli_determinism_on_repo(self):
        script = os.path.join(TOOLS_DIR, "check_story_talk.py")
        r1 = subprocess.run([sys.executable, "-I", script], capture_output=True, text=True, check=False)
        r2 = subprocess.run([sys.executable, "-I", script], capture_output=True, text=True, check=False)
        self.assertEqual(r1.returncode, 0, msg=r1.stdout + r1.stderr)
        self.assertEqual(r1.stdout, r2.stdout)
        self.assertTrue(r1.stdout.startswith("[STORY TALK OK] "))


if __name__ == "__main__":
    unittest.main()
