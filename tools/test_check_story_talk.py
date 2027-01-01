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
                {
                    "id": "p_guard_one",
                    "name": "Lockstep Sentry",
                    "sprite": "hiker",
                    "role": "trainer",
                    "lines": ["Keep your boots off the wet curb."],
                    "guard": {
                        "faction": "seawall",
                        "battle_id": "fix_guard_battle_1",
                        "trainer_pic": 4,
                        "intro_lines": ["This span is sealed tonight.", "Turn back or prove your team."],
                        "prompt_text": "Challenge Lockstep Sentry?",
                        "decline_lines": ["Then stay behind the chalk line."],
                        "win_lines": ["Fair enough. The span is open to you."],
                        "after_line": "The gate stays unlocked from here.",
                    },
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
                    "prompt_text": "Battle Keeper Torven?",
                    "intro_lines": ["Show me steady footwork."],
                    "decline_lines": ["Come back once your party is ready."],
                    "win_lines": ["Steady hands. Keep moving north."],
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
    _write_json(
        os.path.join(data_dir, "lore", "washington-dc", "subway_lines.json"),
        {
            "line_closed": "A chained gate blocks the stairs. The line beyond isn't open yet.",
            "lines": [],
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
            self.assertEqual(counts, {"washington-dc": {"people": 7, "quests": 1, "stage_lines": 1}})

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
        lines = [ln for ln in r1.stdout.splitlines() if ln.strip()]
        self.assertGreaterEqual(len(lines), 2)
        self.assertTrue(lines[0].startswith("[STORY TALK OK] city:washington-dc "))
        for ln in lines[:-1]:
            self.assertTrue(ln.startswith("[STORY TALK OK] city:"))
        self.assertTrue(lines[-1].startswith("[STORY TALK OK] wardens="))

    def test_t_battle_lines_guard_fields(self):
        # Singular alternatives decline_line / win_line / after_lines also pass,
        # and missing each required guard field fails T-battle-lines.
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            base_doc = _read_json(camp)
            base_doc["people"][3]["guard"] = {
                "faction": "seawall",
                "intro_lines": ["Line one.", "Line two."],
                "prompt_text": "Challenge Sentry?",
                "decline_line": "Step back then.",
                "win_line": "Well fought.",
                "after_lines": ["Road stays clear."],
            }
            _write_json(camp, base_doc)
            fails_alt, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertEqual(fails_alt, [], msg=f"singular/plural guard fields should pass: {fails_alt}")

        cases = [
            ("intro_lines_missing", lambda g: g.pop("intro_lines", None), "intro_lines"),
            ("intro_lines_one", lambda g: g.__setitem__("intro_lines", ["Only one."]), "intro_lines"),
            ("intro_lines_three", lambda g: g.__setitem__("intro_lines", ["One.", "Two.", "Three."]), "intro_lines"),
            ("prompt_text_missing", lambda g: g.pop("prompt_text", None), "prompt_text"),
            ("decline_lines_missing", lambda g: g.pop("decline_lines", None), "decline_lines"),
            ("win_lines_missing", lambda g: g.pop("win_lines", None), "win_lines"),
            ("after_line_missing", lambda g: g.pop("after_line", None), "after_line"),
        ]
        for label, mutator, expected_field in cases:
            with self.subTest(case=label):
                with tempfile.TemporaryDirectory() as tmp:
                    data_dir, tests_dir = _build_valid_fixture(tmp)
                    camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
                    doc = _read_json(camp)
                    mutator(doc["people"][3]["guard"])
                    _write_json(camp, doc)
                    fails, _ = _run_fixture_check(data_dir, tests_dir)
                    self.assertTrue(
                        any("T-battle-lines" in f and "p_guard_one" in f and expected_field in f for f in fails),
                        msg=f"{label} did not fail T-battle-lines for {expected_field}: {fails}",
                    )

        # Indoor NPC with a guard block is also checked.
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_valid_fixture(tmp)
            hall = os.path.join(data_dir, "interiors", "washington-dc", "hall.json")
            hdoc = _read_json(hall)
            hdoc["floors"][0]["npcs"][0]["guard"] = {
                "intro_lines": ["Only one indoor line."],
                "prompt_text": "Fight?",
                "decline_lines": ["Leave."],
                "win_lines": ["Pass."],
                "after_line": "Clear.",
            }
            _write_json(hall, hdoc)
            fails_in, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertTrue(
                any("T-battle-lines" in f and "hall.json" in f and "intro_lines" in f for f in fails_in),
                msg=f"indoor guard missing 2nd intro line did not fail: {fails_in}",
            )

    def test_t_battle_lines_quest_step_fields(self):
        for field in ("prompt_text", "intro_lines", "decline_lines", "win_lines"):
            with self.subTest(field=field):
                with tempfile.TemporaryDirectory() as tmp:
                    data_dir, tests_dir = _build_valid_fixture(tmp)
                    qpath = os.path.join(data_dir, "quests", "washington-dc", "main_alpha.json")
                    qdoc = _read_json(qpath)
                    qdoc["steps"][0].pop(field, None)
                    _write_json(qpath, qdoc)
                    fails, _ = _run_fixture_check(data_dir, tests_dir)
                    self.assertTrue(
                        any("T-battle-lines" in f and "main_alpha.json" in f and field in f for f in fails),
                        msg=f"quest trainer_battle missing {field} did not fail: {fails}",
                    )

    def test_t_battle_lines_subway_lines_top_level_line_closed(self):
        for bad_val in (None, "", "   "):
            with self.subTest(bad_val=bad_val):
                with tempfile.TemporaryDirectory() as tmp:
                    data_dir, tests_dir = _build_valid_fixture(tmp)
                    spath = os.path.join(data_dir, "lore", "washington-dc", "subway_lines.json")
                    sdoc = _read_json(spath)
                    if bad_val is None:
                        sdoc.pop("line_closed", None)
                    else:
                        sdoc["line_closed"] = bad_val
                    _write_json(spath, sdoc)
                    fails, _ = _run_fixture_check(data_dir, tests_dir)
                    self.assertTrue(
                        any("T-battle-lines" in f and "subway_lines.json" in f and "line_closed" in f for f in fails),
                        msg=f"subway_lines.json missing/blank line_closed did not fail: {fails}",
                    )


def _build_two_city_fixture(root: str, *, include_dc_marcus: bool = True):
    """Build a minimal valid DC + Philadelphia fixture using real reserved/exempt/reveal defaults."""
    data_dir = os.path.join(root, "data")
    tests_dir = os.path.join(root, "tests")
    cfg_dir = os.path.join(root, "config")
    os.makedirs(tests_dir, exist_ok=True)
    os.makedirs(cfg_dir, exist_ok=True)

    dc_people = [
        {
            "id": "dc_p1",
            "name": "Orderly Kestrel",
            "sprite": "healer",
            "lines": ["Cots stay dry under the awning."],
        },
        {
            "id": "dc_p2",
            "name": "Caretaker Orlo",
            "sprite": "town_man",
            "lines": ["The fog stops at the bridge."],
        },
    ]
    if include_dc_marcus:
        dc_people.append(
            {
                "id": "dc_survivor",
                "name": "Marcus Bell",
                "sprite": "gentleman",
                "lines": ["The halls stay swept."],
            }
        )
    _write_json(
        os.path.join(data_dir, "caricature", "washington-dc", "camp.json"),
        {"people": dc_people},
    )
    dc_reveals = getattr(cst, "REVEAL_PHRASES_BY_CITY", {"washington-dc": cst.REVEAL_PHRASES})[
        "washington-dc"
    ]
    for qfn, phrase in sorted(dc_reveals.items()):
        _write_json(
            os.path.join(data_dir, "quests", "washington-dc", qfn),
            {"id": qfn[:-5], "kind": "main", "start_lines": [f"Remember: {phrase}."]},
        )

    _write_json(
        os.path.join(data_dir, "caricature", "philadelphia", "camp.json"),
        {
            "people": [
                {
                    "id": "phl_p1",
                    "name": "Caretaker Joaquin",
                    "sprite": "town_man",
                    "lines": ["Every lamp on the square stays lit."],
                },
                {
                    "id": "phl_survivor",
                    "name": "Benny Ruiz",
                    "sprite": "ranger",
                    "lines": ["Paint holds the walls together."],
                },
            ]
        },
    )
    _write_json(
        os.path.join(cfg_dir, "neighbourhoods.json"),
        {
            "version": 1,
            "cities": [
                {"place_id": "city:washington-dc"},
                {"place_id": "city:philadelphia"},
            ],
        },
    )
    return data_dir, tests_dir


class TestCheckStoryTalkMultiCity(unittest.TestCase):
    """Item 181 §3.3 step 2: cross-city uniqueness, city-scoped survivors, and per-city reveals."""

    def _run_real_defaults(self, data_dir: str, tests_dir: str):
        return cst.check_story_talk(
            data_dir,
            tests_dir,
            renamed_people=(),
            old_multi_word_names=(),
        )

    def test_case_a_second_city_duplicate_first_name_of_dc_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_two_city_fixture(tmp)
            phl_camp = os.path.join(data_dir, "caricature", "philadelphia", "camp.json")
            doc = _read_json(phl_camp)
            doc["people"].append(
                {"id": "phl_dup", "name": "Porter Orlo", "sprite": "town_man", "lines": ["Hello."]}
            )
            _write_json(phl_camp, doc)
            fails, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertTrue(
                any("T-names-unique: duplicate" in f and "Orlo" in f for f in fails),
                msg=f"expected cross-city duplicate failure, got: {fails}",
            )

    def test_case_b_second_city_one_letter_from_dc_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_two_city_fixture(tmp)
            phl_camp = os.path.join(data_dir, "caricature", "philadelphia", "camp.json")
            doc = _read_json(phl_camp)
            doc["people"].append(
                {"id": "phl_near", "name": "Orla", "sprite": "lass", "lines": ["One edit away."]}
            )
            _write_json(phl_camp, doc)
            fails, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertTrue(
                any("T-names-unique: one-letter-apart" in f and "Orla" in f for f in fails),
                msg=f"expected cross-city 1-edit failure, got: {fails}",
            )

    def test_case_c_benny_ruiz_passes_in_philadelphia_and_fails_in_dc(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_two_city_fixture(tmp)
            fails_ok, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertEqual(fails_ok, [], msg=f"Benny Ruiz should pass in Philadelphia: {fails_ok}")

            dc_camp = os.path.join(data_dir, "caricature", "washington-dc", "camp.json")
            doc = _read_json(dc_camp)
            doc["people"].append(
                {"id": "dc_benny", "name": "Benny Ruiz", "sprite": "ranger", "lines": ["Wrong city."]}
            )
            _write_json(dc_camp, doc)
            fails_dc, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertTrue(
                any("T-names-reserved" in f and "Benny Ruiz" in f for f in fails_dc),
                msg=f"Benny Ruiz should fail T-names-reserved in DC, got: {fails_dc}",
            )

    def test_case_d_marcus_bell_fails_in_philadelphia(self):
        with tempfile.TemporaryDirectory() as tmp:
            # Omit Marcus Bell from DC so failure specifically proves T-names-reserved in Philadelphia.
            data_dir, tests_dir = _build_two_city_fixture(tmp, include_dc_marcus=False)
            phl_camp = os.path.join(data_dir, "caricature", "philadelphia", "camp.json")
            doc = _read_json(phl_camp)
            doc["people"].append(
                {"id": "phl_marcus", "name": "Marcus Bell", "sprite": "gentleman", "lines": ["Wrong city."]}
            )
            _write_json(phl_camp, doc)
            fails, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertTrue(
                any("T-names-reserved" in f and "Marcus Bell" in f for f in fails),
                msg=f"Marcus Bell should fail T-names-reserved in Philadelphia, got: {fails}",
            )

    def test_case_e_philadelphia_quest_missing_reveal_phrase_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_two_city_fixture(tmp)
            qpath = os.path.join(data_dir, "quests", "philadelphia", "main_market_east.json")
            _write_json(
                qpath,
                {
                    "id": "phl_main_market_east",
                    "kind": "main",
                    "start_lines": ["The stalls stayed quiet through the winter."],
                },
            )
            fails, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertTrue(
                any("T-reveal" in f and "main_market_east.json" in f for f in fails),
                msg=f"expected Philadelphia T-reveal failure, got: {fails}",
            )

            # With its reveal phrase present, this quest passes even while the other 7 do not exist yet.
            _write_json(
                qpath,
                {
                    "id": "phl_main_market_east",
                    "kind": "main",
                    "start_lines": ["Reading Terminal stayed open on trades all month."],
                },
            )
            fails_after, _ = self._run_real_defaults(data_dir, tests_dir)
            self.assertEqual(fails_after, [], msg=f"expected pass with reveal phrase, got: {fails_after}")

    def test_cli_prints_one_line_per_city_in_roster_order(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir = _build_two_city_fixture(tmp)
            fails, counts = self._run_real_defaults(data_dir, tests_dir)
            self.assertEqual(fails, [])
            self.assertEqual(list(counts.keys()), ["washington-dc", "philadelphia"])
            self.assertEqual(counts["washington-dc"], {"people": 3, "quests": 8, "stage_lines": 0})
            self.assertEqual(counts["philadelphia"], {"people": 2, "quests": 0, "stage_lines": 0})

            # Subprocess CLI test with non-alphabetical roster order (pittsburgh before philadelphia).
            cli_root = os.path.join(tmp, "cli")
            cli_data = os.path.join(cli_root, "data")
            _write_json(
                os.path.join(cli_data, "caricature", "philadelphia", "camp.json"),
                {"people": [{"id": "p_phl", "name": "Benny Ruiz", "sprite": "ranger", "lines": ["Fresh paint."]}]},
            )
            _write_json(
                os.path.join(cli_data, "caricature", "pittsburgh", "camp.json"),
                {"people": [{"id": "p_pit", "name": "Caretaker Orlo", "sprite": "town_man", "lines": ["Bridges hold."]}]},
            )
            roster_path = os.path.join(cli_root, "config", "neighbourhoods.json")
            _write_json(
                roster_path,
                {
                    "version": 1,
                    "cities": [
                        {"place_id": "city:pittsburgh"},
                        {"place_id": "city:philadelphia"},
                    ],
                },
            )
            script = os.path.join(TOOLS_DIR, "check_story_talk.py")
            res = subprocess.run(
                [sys.executable, "-I", script, "--data-dir", cli_data, "--roster", roster_path, "--no-tests-scan"],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(res.returncode, 0, msg=res.stdout + res.stderr)
            self.assertEqual(
                res.stdout.splitlines(),
                [
                    "[STORY TALK OK] city:pittsburgh people=1 quests=0 stage_lines=0",
                    "[STORY TALK OK] city:philadelphia people=1 quests=0 stage_lines=0",
                ],
            )


def _build_valid_wardens_fixture(root: str):
    """Build a synthetic game/ layout with config/wardens.json and story/wardens.gd using made-up names only."""
    data_dir, tests_dir = _build_valid_fixture(root)
    wardens_path = os.path.join(root, "config", "wardens.json")
    wardens_gd = os.path.join(root, "story", "wardens.gd")
    os.makedirs(os.path.dirname(wardens_gd), exist_ok=True)
    with open(wardens_gd, "w", encoding="utf-8") as fh:
        fh.write('const BUILT_PERKS: Array[String] = ["ember"]\n')
    _write_json(
        wardens_path,
        {
            "keystone_lines": [
                "The five Anchors hum together in your bag.",
                "Your team can unlock its full strength now.",
            ],
            "echo": {
                "defeat_lines": [
                    "The mist falls back into quiet air.",
                    "Every street stands firm in daylight.",
                ]
            },
            "wardens": [
                {
                    "id": "warden_north",
                    "name": "Kestrel Tarn",
                    "perk_id": "lantern",
                    "trial_rule": {"kind": "dusk", "night_only": True},
                    "dialogue": {
                        "intro_lines": ["You walked the north road.", "My trial is fought after dark."],
                        "prompt_text": "Begin Kestrel Tarn's trial?",
                        "decline_lines": ["Come back once dusk settles."],
                        "night_locked_line": "Wait until nightfall before stepping in.",
                        "victory_lines": [
                            "Steady hands in the cold. Take this Anchor.",
                            "The mist avoids places where lanterns keep burning.",
                        ],
                        "rematch_intro_lines": ["Ready for a harder night watch?"],
                        "rematch_prompt_text": "Face Kestrel Tarn in a rematch?",
                        "rematch_victory_lines": ["You held your lantern high."],
                    },
                },
                {
                    "id": "warden_mid",
                    "name": "Orlo Ridge",
                    "perk_id": "ember",
                    "trial_rule": {"kind": "sparks", "party_limit": 3},
                    "dialogue": {
                        "intro_lines": ["You crossed the valley.", "Bring three partners to this match."],
                        "prompt_text": "Begin Orlo Ridge's trial?",
                        "decline_lines": ["Arrange your lead three and knock again."],
                        "victory_lines": [
                            "Clean work under pressure. The Anchor is yours.",
                            "The fog feeds on idle wires, so we keep them by hand.",
                            "Keep an extra flint from my bench for every drawer you check.",
                        ],
                        "rematch_intro_lines": ["Want another match at full pace?"],
                        "rematch_prompt_text": "Face Orlo Ridge in a rematch?",
                        "rematch_victory_lines": ["The benches stay warm tonight."],
                    },
                },
                {
                    "id": "warden_high",
                    "name": "Vesper Loom",
                    "perk_id": "rope",
                    "trial_rule": {"kind": "ridge", "waves": 2, "wave_size": 3},
                    "dialogue": {
                        "intro_lines": ["You climbed every pass.", "Two squads, no rest between."],
                        "prompt_text": "Begin Vesper Loom's trial?",
                        "decline_lines": ["Catch your breath before the ridge."],
                        "wave_between_lines": ["First squad down. Hold your footing for the next."],
                        "victory_lines": [
                            "You reached the crest without folding.",
                            "Thin spots open on the ridge and close again by dawn.",
                        ],
                        "rematch_intro_lines": ["Up for a steeper ridge tonight?"],
                        "rematch_prompt_text": "Face Vesper Loom in a rematch?",
                        "rematch_victory_lines": ["Still standing at the summit."],
                    },
                },
            ],
        },
    )
    return data_dir, tests_dir, wardens_path, wardens_gd


class TestWardensStoryTalk(unittest.TestCase):
    def test_valid_wardens_fixture_and_cli_ok_line(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir, tests_dir, wpath, wgd = _build_valid_wardens_fixture(tmp)
            fails, counts = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertEqual(fails, [])
            self.assertEqual(counts, {"wardens": 3, "lines": 30, "narrator": 4})

            fails_all, _ = _run_fixture_check(data_dir, tests_dir)
            self.assertEqual(fails_all, [])

            # CLI prints city line followed by wardens line (build minimal clean city for real defaults)
            cli_root = os.path.join(tmp, "cli")
            cli_data = os.path.join(cli_root, "data")
            _write_json(
                os.path.join(cli_data, "caricature", "pittsburgh", "camp.json"),
                {"people": [{"id": "p_pit", "name": "Caretaker Orlo", "sprite": "town_man", "lines": ["Bridges hold."]}]},
            )
            _write_json(os.path.join(cli_root, "config", "wardens.json"), _read_json(wpath))
            os.makedirs(os.path.join(cli_root, "story"), exist_ok=True)
            with open(os.path.join(cli_root, "story", "wardens.gd"), "w", encoding="utf-8") as fh:
                fh.write('const BUILT_PERKS: Array[String] = ["ember"]\n')
            script = os.path.join(TOOLS_DIR, "check_story_talk.py")
            res = subprocess.run(
                [sys.executable, "-I", script, "--data-dir", cli_data, "--no-tests-scan"],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(res.returncode, 0, msg=res.stdout + res.stderr)
            self.assertEqual(
                res.stdout.splitlines(),
                [
                    "[STORY TALK OK] city:pittsburgh people=1 quests=0 stage_lines=0",
                    "[STORY TALK OK] wardens=3 lines=30 narrator=4",
                ],
            )

    def test_required_fields_and_victory_min_two(self):
        for field in (
            "intro_lines",
            "prompt_text",
            "decline_lines",
            "victory_lines",
            "rematch_intro_lines",
            "rematch_prompt_text",
            "rematch_victory_lines",
        ):
            with tempfile.TemporaryDirectory() as tmp:
                _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
                doc = _read_json(wpath)
                doc["wardens"][0]["dialogue"][field] = [] if field.endswith("_lines") else ""
                _write_json(wpath, doc)
                fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
                self.assertTrue(
                    any(f"warden_north.{field}" in f for f in fails),
                    msg=f"expected failure for empty {field}, got: {fails}",
                )
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["wardens"][0]["dialogue"]["victory_lines"] = ["Only one line."]
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_north.victory_lines" in f and "at least 2" in f for f in fails))

    def test_night_locked_and_wave_between_presence_rules(self):
        # Missing night_locked_line when night_only=true -> red; restored -> green
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            del doc["wardens"][0]["dialogue"]["night_locked_line"]
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_north.night_locked_line" in f for f in fails))

        # Unexpected night_locked_line when night_only=false -> red
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["wardens"][1]["dialogue"]["night_locked_line"] = "Extra night line."
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_mid.night_locked_line" in f and "forbidden" in f for f in fails))

        # Missing wave_between_lines when waves > 1 -> red
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            del doc["wardens"][2]["dialogue"]["wave_between_lines"]
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_high.wave_between_lines" in f for f in fails))

        # Unexpected wave_between_lines when waves <= 1 -> red
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["wardens"][1]["dialogue"]["wave_between_lines"] = ["No waves here."]
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_mid.wave_between_lines" in f and "forbidden" in f for f in fails))

    def test_line_length_double_space_and_accent_rules(self):
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["wardens"][0]["dialogue"]["decline_lines"][0] = "A" * 121
            doc["wardens"][1]["dialogue"]["decline_lines"][0] = "Two  spaces here."
            doc["wardens"][2]["dialogue"]["decline_lines"][0] = "Your Pokemon await."
            doc["keystone_lines"][0] = "Keystone  with double space."
            doc["echo"]["defeat_lines"][0] = "The Pokemon mist fades."
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_north.decline_lines[0]" in f and "121" in f for f in fails))
            self.assertTrue(any("warden_mid.decline_lines[0]" in f and "double spaces" in f for f in fails))
            self.assertTrue(any("warden_high.decline_lines[0]" in f and "accent" in f for f in fails))
            self.assertTrue(any("narrator.keystone_lines[0]" in f and "double spaces" in f for f in fails))
            self.assertTrue(any("echo.defeat_lines[0]" in f and "accent" in f for f in fails))

    def test_self_name_narrator_leak_and_prompt_name_required(self):
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["wardens"][1]["dialogue"]["intro_lines"][0] = "Orlo Ridge turns a rusty hand crank."
            doc["wardens"][1]["dialogue"]["prompt_text"] = "Begin the trial?"
            doc["wardens"][1]["dialogue"]["rematch_prompt_text"] = "Try a rematch?"
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("warden_mid.intro_lines[0]" in f and "narrator line" in f for f in fails))
            self.assertTrue(any("warden_mid.prompt_text[0]" in f and "Orlo Ridge" in f for f in fails))
            self.assertTrue(any("warden_mid.rematch_prompt_text[0]" in f and "Orlo Ridge" in f for f in fails))

    def test_narrator_missing_and_unbuilt_perk_promise_rule(self):
        with tempfile.TemporaryDirectory() as tmp:
            _d, _t, wpath, wgd = _build_valid_wardens_fixture(tmp)
            doc = _read_json(wpath)
            doc["keystone_lines"] = []
            doc["echo"] = {}
            doc["wardens"][0]["dialogue"]["victory_lines"].append("Extra unbuilt lantern promise.")
            _write_json(wpath, doc)
            fails, _ = cst.check_wardens_talk(wpath, wardens_gd_path=wgd)
            self.assertTrue(any("narrator.keystone_lines[0]" in f for f in fails))
            self.assertTrue(any("echo.defeat_lines[0]" in f for f in fails))
            self.assertTrue(any("warden_north.victory_lines[2]" in f and "unbuilt perk 'lantern'" in f for f in fails))


if __name__ == "__main__":
    unittest.main()
