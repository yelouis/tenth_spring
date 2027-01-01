#!/usr/bin/env python3
"""Story-talk contract validator for every city present (Items 168, 181 / M229, M243).

Reads ONLY game/data/, game/config/neighbourhoods.json (for roster order) and
game/tests/ (never docs/; standing constraint 18).
Prints one `[STORY TALK OK] city:<slug> people=<n> quests=<n> stage_lines=<n>`
line per city present in roster order on pass, or one deterministic failure line
per violation and exits 1.
"""

import argparse
import json
import os
import re
import sys
import unicodedata

MAX_LINE_LENGTH = 120

LEADING_TITLES = (
    "Gate Guard",
    "Lock-Keeper",
    "Quartermaster",
    "Storekeeper",
    "Chronicler",
    "Archivist",
    "Caretaker",
    "Carpenter",
    "Lamppost",
    "Watchman",
    "Curator",
    "Lookout",
    "Orderly",
    "Steward",
    "Keeper",
    "Little",
    "Porter",
    "Elder",
    "Guide",
    "Nurse",
    "Scout",
    "Dr.",
    "Old",
)

RESERVED_NAMES = (
    # Nine Wardens
    "Maren",
    "Dex",
    "Lucía",
    "Amos",
    "Rosa",
    "Ingrid",
    "Calla",
    "Silas",
    "June",
    # Survivors of all 27 cities (each city exempts its own full name below)
    "Theo",
    "Iris",
    "Ned",
    "Priya",
    "Benny",
    "Dorota",
    "Marcus",
    "Keisha",
    "Rafael",
    "Lorraine",
    "Darnell",
    "Hank",
    "Celestine",
    "Amir",
    "Jess",
    "Mae",
    "Andre",
    "Rosie",
    "Siri",
    "Calvin",
    "Rita",
    "Lucky",
    "Hana",
    "Elena",
    "Kenji",
    "Valentina",
    "Nora",
    # Dr. Ruth Calder
    "Ruth",
)

EXEMPT_FULL_NAMES_BY_CITY = {
    "washington-dc": frozenset(
        (
            "Theo Vasquez",
            "Dot Halloran",
            "Lock-Keeper Sam",
            "Ada Lindqvist",
            "Marcus Bell",
            "Owen Bell",
        )
    ),
    "philadelphia": frozenset(
        (
            "Benny Ruiz",
        )
    ),
    "pittsburgh": frozenset(
        (
            "Dorota Zielinski",
        )
    ),
    "new-york": frozenset(
        (
            "Priya Nandakumar",
        )
    ),
}

EXEMPT_FULL_NAMES = EXEMPT_FULL_NAMES_BY_CITY["washington-dc"]

# 57 renamed DC people from the Item 168 contract: (id, old_name, new_name)
RENAMED_PEOPLE = (
    ("camp_healer_clara", "Healer Clara", "Orderly Pell"),
    ("camp_lamplighter_jude", "Jude the Lamplighter", "Jasper the Lamplighter"),
    ("camp_elder_mae", "Elder Mae", "Elder Agnes"),
    ("camp_trader_sam", "Trader Sam", "Quartermaster Abe"),
    ("camp_gardener_tessa", "Tessa", "Margot"),
    ("camp_kid_rose", "Little Rose", "Little Robin"),
    ("camp_archivist_rowan", "Archivist Rowan", "Archivist Quentin"),
    ("camp_baker_june", "June", "Hattie"),
    ("camp_carpenter_nora", "Carpenter Nora", "Carpenter Alex"),
    ("npc_camp_old_arthur", "Old Arthur", "Old Gideon"),
    ("npc_camp_nurse_hana", "Nurse Hana", "Nurse Odette"),
    ("npc_camp_trader_tomas", "Trader Tomas", "Storekeeper Lou"),
    ("nm_lamplighter_sam", "Sam", "Barnaby"),
    ("npc_monument_keeper", "Shaft Watchman", "Watchman Odell"),
    ("npc_apex_scout", "Lookout Scout", "Lookout Gil"),
    ("tb_arborist_kenji", "Kenji", "Toshi"),
    ("tb_boater_claire", "Claire", "Ferris"),
    ("tb_painter_lin", "Lin", "Elsie"),
    ("npc_tb_hana", "Hana", "Hester"),
    ("npc_dc_arthur", "Arthur", "Ansel"),
    ("ch_guard_marcus", "Marcus Bell", "Porter Elwood"),
    ("ch_lamplighter_nora", "Nora", "Wade"),
    ("ch_scholar_dev", "Dev", "Aldo"),
    ("npc_ch_clara", "Clara", "Hazel"),
    ("npc_ch_owen", "Owen", "Ezra"),
    ("us_lamplighter_ada", "Ada", "Quinn"),
    ("us_engineer_ruth", "Ruth", "Wren"),
    ("npc_us_nina", "Nina", "Harriet"),
    ("npc_us_hector", "Hector", "Teddy"),
    ("gt_watchman_cole", "Cole", "Ilse"),
    ("gt_trader_may", "May", "Otto"),
    ("npc_gt_elena", "Elena Vance", "Josiah Abbott"),
    ("npc_gt_hector", "Hector Ruiz", "Dmitri Lowe"),
    ("wp_lamplighter_maya", "Maya", "Mack"),
    ("wp_botanist_paul", "Paul", "Rupert"),
    ("wp_scout_ivy", "Ivy", "Linnea"),
    ("npc_wp_soren", "Soren", "Sabine"),
    ("lm_lamplighter_owen", "Owen", "Lyle"),
    ("npc_lm_mei", "Mei", "Imelda"),
    ("npc_memorial_warden", "Chamber Envoy", "Steward Hollis"),
    ("rt_ca_keeper", "Victor", "Ambrose"),
    ("rt_ca_walker", "Tessa", "Lottie"),
    ("rt_cg_walker", "Nora", "Wilma"),
    ("rt_ma_guide", "Sam", "Gus"),
    ("rt_ma_clerk", "Elena", "Prue"),
    ("rt_mg_scout", "Claire", "Maude"),
    ("rt_pa_courier", "Devon", "Cass"),
    ("rt_pa_archivist", "Mina", "Edwin"),
    ("rt_pr_boater", "Sora", "Wyatt"),
    ("rt_pr_musician", "Iris", "Fern"),
    ("rt_qs_walker", "Hannah", "Polly"),
    ("rt_rc1_ranger", "Caleb", "Carys"),
    ("rt_rc1_hiker", "June", "Rufus"),
    ("rt_rc2_ranger", "Bram", "Delphine"),
    ("rt_us_guard", "Owen", "Nadia"),
    ("rt_wp1_stroller", "Arthur", "Clem"),
    ("rt_wp2_botanist", "Mei", "Constance"),
)

OLD_MULTI_WORD_NAMES = (
    "Healer Clara",
    "Jude the Lamplighter",
    "Elder Mae",
    "Trader Sam",
    "Little Rose",
    "Archivist Rowan",
    "Carpenter Nora",
    "Old Arthur",
    "Nurse Hana",
    "Trader Tomas",
    "Shaft Watchman",
    "Lookout Scout",
    "Elena Vance",
    "Hector Ruiz",
    "Chamber Envoy",
)

REVEAL_PHRASES_BY_CITY = {
    "washington-dc": {
        "main_capitol_hill.json": "rooms nobody visits fade first",
        "main_national_mall.json": "the Green Tide's edge",
        "main_tidal_basin.json": "tenth bloom",
        "main_dupont_circle.json": "never grew wild",
        "main_union_station.json": "doors open and nobody aboard",
        "main_georgetown.json": "wall of green",
        "main_woodley_park.json": "the ones that chose to",
        "main_lincoln_memorial.json": "fight fairly",
    },
    "philadelphia": {
        "main_market_east.json": "stayed open on trades",
        "main_logan_square.json": "followed the wires up",
        "main_south_street.json": "a kind of presence",
        "main_fairmount.json": "the fog stays at the bottom",
        "main_university_city.json": "the fog came up the tracks",
        "main_south_philadelphia.json": "drank the mains first",
        "main_wissahickon.json": "nobody ever piped it",
        "main_old_city.json": "walked the whole city first",
    },
    "pittsburgh": {
        "main_the_point.json": "rose first where the rivers met",
        "main_north_shore.json": "a bridge nobody crosses",
        "main_mount_washington.json": "nothing to drink up here",
        "main_strip_district.json": "a street that wakes before it",
        "main_oakland.json": "kept holding classes",
        "main_schenley_park.json": "fed the stoves by hand",
        "main_carrie_furnace.json": "found them empty",
        "main_south_side_flats.json": "tripped first",
    },
    "new-york": {
        "main_chinatown.json": "kept calling each other by lantern",
        "main_dumbo.json": "turned by hand never needed them",
        "main_greenwich_village.json": "kept the ward by lamp",
        "main_midtown.json": "gather where music used to play",
        "main_grand_central.json": "carries a whisper from corner to corner",
        "main_central_park_west.json": "nothing runs through stone",
        "main_coney_island.json": "the tide still walks this beach",
        "main_the_battery.json": "no tunnel ever reached this island",
    },
}

REVEAL_PHRASES = REVEAL_PHRASES_BY_CITY["washington-dc"]
RENAMED_PEOPLE_BY_CITY = {"washington-dc": RENAMED_PEOPLE}

VALID_QUEST_KINDS = frozenset(("main", "truth", "key_item", "side"))
TEXT_SCAN_EXTS = frozenset((".gd", ".py", ".json", ".tscn", ".txt", ".cfg"))
UNACCENTED_RE = re.compile(r"pokemon", re.IGNORECASE)
TRAILING_THE_RE = re.compile(r"\s+the\s+\S+$")
BUILT_PERKS_RE = re.compile(r"const\s+BUILT_PERKS\b[^=]*=\s*\[([^\]]*)\]", re.DOTALL)
WARDEN_REQUIRED_LIST_FIELDS = (
    "intro_lines",
    "decline_lines",
    "victory_lines",
    "rematch_intro_lines",
    "rematch_victory_lines",
)
WARDEN_REQUIRED_STR_FIELDS = ("prompt_text", "rematch_prompt_text")
WARDEN_SPOKEN_FIELDS = (
    "intro_lines",
    "decline_lines",
    "night_locked_line",
    "wave_between_lines",
    "victory_lines",
    "rematch_intro_lines",
    "rematch_victory_lines",
)


def normalize_name(text: str) -> str:
    """Lowercase and strip combining accent marks (e.g. Lucía -> lucia)."""
    decomposed = unicodedata.normalize("NFD", text.strip())
    stripped = "".join(ch for ch in decomposed if unicodedata.category(ch) != "Mn")
    return stripped.lower()


def is_within_one_edit(a: str, b: str) -> bool:
    """True iff Levenshtein distance(a, b) <= 1."""
    if a == b:
        return True
    la, lb = len(a), len(b)
    if abs(la - lb) > 1:
        return False
    if la == lb:
        diffs = 0
        for ca, cb in zip(a, b):
            if ca != cb:
                diffs += 1
                if diffs > 1:
                    return False
        return True
    if la > lb:
        a, b = b, a
    i = 0
    j = 0
    diffs = 0
    while i < len(a) and j < len(b):
        if a[i] != b[j]:
            diffs += 1
            if diffs > 1:
                return False
            j += 1
        else:
            i += 1
            j += 1
    return True


def extract_first_name(full_name: str, leading_titles=LEADING_TITLES) -> str:
    """Drop trailing ' the <Word>' and repeated leading titles; return first remaining word."""
    s = full_name.strip()
    s = TRAILING_THE_RE.sub("", s).strip()
    ordered_titles = sorted(leading_titles, key=len, reverse=True)
    changed = True
    while changed:
        changed = False
        for title in ordered_titles:
            prefix = title + " "
            if s.startswith(prefix):
                s = s[len(prefix) :].strip()
                changed = True
                break
    parts = s.split()
    return parts[0] if parts else ""


def _iter_json_files(root_dir: str):
    if not os.path.isdir(root_dir):
        return []
    found = []
    for cur_root, dirnames, filenames in os.walk(root_dir):
        dirnames.sort()
        for fn in sorted(filenames):
            if fn.endswith(".json"):
                found.append(os.path.join(cur_root, fn))
    return found


def _iter_strings(obj, path=""):
    if isinstance(obj, dict):
        for k in sorted(obj.keys()):
            sub = f"{path}.{k}" if path else k
            yield from _iter_strings(obj[k], sub)
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            yield from _iter_strings(item, f"{path}[{idx}]")
    elif isinstance(obj, str):
        yield path, obj


def _iter_quest_line_entries(obj, path=""):
    """Yield (field_path, line_str) for every entry in `lines` and `*_lines` arrays."""
    if isinstance(obj, dict):
        for k in sorted(obj.keys()):
            v = obj[k]
            sub = f"{path}.{k}" if path else k
            if (k == "lines" or k.endswith("_lines")) and isinstance(v, list):
                for idx, item in enumerate(v):
                    if isinstance(item, str):
                        yield f"{sub}[{idx}]", item
            else:
                yield from _iter_quest_line_entries(v, sub)
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            yield from _iter_quest_line_entries(item, f"{path}[{idx}]")


def _collect_quest_placed_people(obj, rel_file, path=""):
    """Find quest entries placing someone on a map (have both `at` and `sprite`)."""
    out = []
    if isinstance(obj, dict):
        if "at" in obj and "sprite" in obj:
            pid = str(obj.get("npc_id") or obj.get("id") or "").strip()
            pname = str(obj.get("npc_name") or obj.get("name") or "").strip()
            if pid or pname:
                out.append((pid, pname, f"{rel_file}:{path}"))
        for k in sorted(obj.keys()):
            sub = f"{path}.{k}" if path else k
            out.extend(_collect_quest_placed_people(obj[k], rel_file, sub))
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            out.extend(_collect_quest_placed_people(item, rel_file, f"{path}[{idx}]"))
    return out


def _load_roster_city_order(roster_path: str | None) -> list[str]:
    if not roster_path or not os.path.isfile(roster_path):
        return []
    try:
        with open(roster_path, "r", encoding="utf-8") as f:
            doc = json.load(f)
    except Exception:
        return []
    order = []
    if isinstance(doc, dict) and isinstance(doc.get("cities"), list):
        for c in doc["cities"]:
            if not isinstance(c, dict):
                continue
            pid = str(c.get("place_id", "")).strip()
            if not pid:
                continue
            slug = pid.split(":", 1)[1] if ":" in pid else pid
            if slug and slug not in order:
                order.append(slug)
    return order


def _discover_city_slugs(data_dir: str, roster_path: str | None = None) -> list[str]:
    found = set()
    for bucket in ("caricature", "interiors", "quests", "lore"):
        bdir = os.path.join(data_dir, bucket)
        if not os.path.isdir(bdir):
            continue
        for entry in os.listdir(bdir):
            if entry.startswith("."):
                continue
            if os.path.isdir(os.path.join(bdir, entry)):
                found.add(entry)
    roster_order = _load_roster_city_order(roster_path)
    ordered = [s for s in roster_order if s in found]
    for s in sorted(found):
        if s not in ordered:
            ordered.append(s)
    return ordered


def _coerce_exempt_by_city(exempt_full_names) -> dict[str, frozenset[str]]:
    if exempt_full_names is None:
        return EXEMPT_FULL_NAMES_BY_CITY
    if isinstance(exempt_full_names, dict):
        return {str(k): frozenset(v) for k, v in exempt_full_names.items()}
    return {"washington-dc": frozenset(exempt_full_names)}


def _coerce_reveals_by_city(reveal_phrases) -> dict[str, dict[str, str]]:
    if reveal_phrases is None:
        return REVEAL_PHRASES_BY_CITY
    if isinstance(reveal_phrases, dict):
        if not reveal_phrases:
            return {}
        first_val = next(iter(reveal_phrases.values()))
        if isinstance(first_val, dict):
            return {str(k): dict(v) for k, v in reveal_phrases.items()}
        return {"washington-dc": dict(reveal_phrases)}
    return {}


def _coerce_renamed_by_city(renamed_people) -> dict[str, tuple]:
    if renamed_people is None:
        return RENAMED_PEOPLE_BY_CITY
    if isinstance(renamed_people, dict):
        return {str(k): tuple(v) for k, v in renamed_people.items()}
    return {"washington-dc": tuple(renamed_people)}


def _has_nonempty_str(obj: dict, key: str) -> bool:
    val = obj.get(key)
    return isinstance(val, str) and bool(val.strip())


def _has_nonempty_lines(obj: dict, *keys: str) -> bool:
    for key in keys:
        val = obj.get(key)
        if isinstance(val, str) and val.strip():
            return True
        if isinstance(val, list) and val and all(isinstance(x, str) and bool(x.strip()) for x in val):
            return True
    return False


def _check_guard_battle_lines(person: dict, rel: str, fallback_who: str, failures: list[str]) -> None:
    guard = person.get("guard")
    if not isinstance(guard, dict):
        return
    who = str(person.get("id") or person.get("name") or fallback_who).strip()
    intro = guard.get("intro_lines")
    if not (
        isinstance(intro, list)
        and len(intro) == 2
        and all(isinstance(ln, str) and bool(ln.strip()) for ln in intro)
    ):
        failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks intro_lines")
    if not _has_nonempty_str(guard, "prompt_text"):
        failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks prompt_text")
    if not _has_nonempty_lines(guard, "decline_lines", "decline_line"):
        failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks decline_lines")
    if not _has_nonempty_lines(guard, "win_lines", "win_line"):
        failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks win_lines")
    if not _has_nonempty_lines(guard, "after_line", "after_lines"):
        failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks after_line")


def _check_quest_battle_lines(doc, rel: str, failures: list[str]) -> None:
    if not isinstance(doc, dict):
        return
    qid = str(doc.get("id") or rel).strip()
    steps = doc.get("steps")
    if not isinstance(steps, list):
        return
    for sidx, step in enumerate(steps):
        if not isinstance(step, dict) or str(step.get("trigger", "")).strip() != "trainer_battle":
            continue
        sid = str(step.get("id") or step.get("npc_id") or f"steps[{sidx}]").strip()
        who = f"{qid}:{sid}"
        if not _has_nonempty_str(step, "prompt_text"):
            failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks prompt_text")
        if not _has_nonempty_lines(step, "intro_lines"):
            failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks intro_lines")
        if not _has_nonempty_lines(step, "decline_lines"):
            failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks decline_lines")
        if not _has_nonempty_lines(step, "win_lines"):
            failures.append(f"[STORY TALK FAIL] T-battle-lines {rel}: {who} lacks win_lines")


def _read_built_perks(wardens_gd_path: str | None) -> set[str]:
    if not wardens_gd_path or not os.path.isfile(wardens_gd_path):
        return set()
    with open(wardens_gd_path, "r", encoding="utf-8") as fh:
        src = fh.read()
    m = BUILT_PERKS_RE.search(src)
    if not m:
        return set()
    return {p.strip().lower() for p in re.findall(r'"([^"]+)"', m.group(1)) if p.strip()}


def _check_warden_line_style(
    failures: list[str],
    owner_id: str,
    field: str,
    idx: int,
    line: str,
    max_line_length: int,
) -> None:
    if len(line) > max_line_length:
        failures.append(
            f"[STORY TALK FAIL] T-wardens: {owner_id}.{field}[{idx}] length {len(line)} > {max_line_length}: '{line}'"
        )
    if "  " in line:
        failures.append(
            f"[STORY TALK FAIL] T-wardens: {owner_id}.{field}[{idx}] has double spaces: '{line}'"
        )
    if UNACCENTED_RE.search(line):
        failures.append(
            f"[STORY TALK FAIL] T-wardens: {owner_id}.{field}[{idx}] writes 'Pokemon' without accent: '{line}'"
        )


def check_wardens_talk(
    wardens_path: str,
    *,
    wardens_gd_path: str | None = None,
    max_line_length: int = MAX_LINE_LENGTH,
):
    """Run Check 9 (T-wardens) on wardens.json if present. Returns (failures, counts_or_None)."""
    if not wardens_path or not os.path.isfile(wardens_path):
        return [], None
    failures: list[str] = []
    with open(wardens_path, "r", encoding="utf-8") as fh:
        doc = json.load(fh)
    if not isinstance(doc, dict):
        return [f"[STORY TALK FAIL] T-wardens: root.doc[0] is not an object: ''"], None

    if wardens_gd_path is None:
        game_dir = os.path.dirname(os.path.dirname(os.path.abspath(wardens_path)))
        cand = os.path.join(game_dir, "story", "wardens.gd")
        if os.path.isfile(cand):
            wardens_gd_path = cand
        else:
            repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
            wardens_gd_path = os.path.join(repo_root, "game", "story", "wardens.gd")
    built_perks = _read_built_perks(wardens_gd_path)

    wardens = doc.get("wardens")
    if not isinstance(wardens, list) or not wardens:
        failures.append("[STORY TALK FAIL] T-wardens: root.wardens[0] is missing or empty: ''")
        wardens = []

    total_warden_lines = 0
    for w_idx, w in enumerate(wardens):
        if not isinstance(w, dict):
            failures.append(f"[STORY TALK FAIL] T-wardens: wardens[{w_idx}].entry[0] is not an object: ''")
            continue
        wid = str(w.get("id") or f"warden_{w_idx}").strip()
        wname = str(w.get("name") or "").strip()
        dlg = w.get("dialogue")
        if not isinstance(dlg, dict):
            failures.append(f"[STORY TALK FAIL] T-wardens: {wid}.dialogue[0] is missing or not an object: ''")
            continue
        rule = w.get("trial_rule") if isinstance(w.get("trial_rule"), dict) else {}

        # Required list fields
        for fld in WARDEN_REQUIRED_LIST_FIELDS:
            val = dlg.get(fld)
            if not isinstance(val, list) or not val or not all(isinstance(x, str) and x.strip() for x in val):
                failures.append(f"[STORY TALK FAIL] T-wardens: {wid}.{fld}[0] is missing or empty: ''")
            else:
                total_warden_lines += len(val)
                for i, ln in enumerate(val):
                    _check_warden_line_style(failures, wid, fld, i, ln, max_line_length)

        # Required prompt string fields (must hold Warden's full name)
        for fld in WARDEN_REQUIRED_STR_FIELDS:
            val = dlg.get(fld)
            if not isinstance(val, str) or not val.strip():
                failures.append(f"[STORY TALK FAIL] T-wardens: {wid}.{fld}[0] is missing or empty: ''")
            else:
                total_warden_lines += 1
                _check_warden_line_style(failures, wid, fld, 0, val, max_line_length)
                if wname and wname not in val:
                    failures.append(
                        f"[STORY TALK FAIL] T-wardens: {wid}.{fld}[0] does not contain '{wname}': '{val}'"
                    )

        # victory_lines length rules (>= 2; exactly 2 if perk not yet built)
        vlines = dlg.get("victory_lines")
        if isinstance(vlines, list):
            if len(vlines) < 2:
                sample = vlines[0] if vlines and isinstance(vlines[0], str) else ""
                failures.append(
                    f"[STORY TALK FAIL] T-wardens: {wid}.victory_lines[{len(vlines)}] needs at least 2 lines: '{sample}'"
                )
            perk_id = str(w.get("perk_id") or "").strip().lower()
            if perk_id not in built_perks and len(vlines) > 2:
                extra = vlines[2] if isinstance(vlines[2], str) else str(vlines[2])
                failures.append(
                    f"[STORY TALK FAIL] T-wardens: {wid}.victory_lines[2] promises unbuilt perk '{perk_id}' (expected 2 lines): '{extra}'"
                )

        # night_locked_line iff trial_rule.night_only is true
        night_only = bool(rule.get("night_only", False))
        has_night = "night_locked_line" in dlg
        if night_only:
            nval = dlg.get("night_locked_line")
            if not isinstance(nval, str) or not nval.strip():
                failures.append(
                    f"[STORY TALK FAIL] T-wardens: {wid}.night_locked_line[0] required for night_only trial: ''"
                )
            else:
                total_warden_lines += 1
                _check_warden_line_style(failures, wid, "night_locked_line", 0, nval, max_line_length)
        elif has_night:
            nval = dlg.get("night_locked_line")
            failures.append(
                f"[STORY TALK FAIL] T-wardens: {wid}.night_locked_line[0] forbidden when trial is not night_only: '{nval}'"
            )

        # wave_between_lines iff trial_rule.waves > 1
        multi_wave = int(rule.get("waves", 1)) > 1
        has_wave = "wave_between_lines" in dlg
        if multi_wave:
            wval = dlg.get("wave_between_lines")
            if not isinstance(wval, list) or not wval or not all(isinstance(x, str) and x.strip() for x in wval):
                failures.append(
                    f"[STORY TALK FAIL] T-wardens: {wid}.wave_between_lines[0] required when waves > 1: ''"
                )
            else:
                total_warden_lines += len(wval)
                for i, ln in enumerate(wval):
                    _check_warden_line_style(failures, wid, "wave_between_lines", i, ln, max_line_length)
        elif has_wave:
            wval = dlg.get("wave_between_lines")
            sample = wval[0] if isinstance(wval, list) and wval else str(wval)
            failures.append(
                f"[STORY TALK FAIL] T-wardens: {wid}.wave_between_lines[0] forbidden when waves <= 1: '{sample}'"
            )

        # Spoken lines must never contain the Warden's own full name (narrator leak)
        if wname:
            wname_lo = wname.lower()
            for fld in WARDEN_SPOKEN_FIELDS:
                if fld not in dlg:
                    continue
                val = dlg.get(fld)
                if isinstance(val, str):
                    if wname_lo in val.lower():
                        failures.append(
                            f"[STORY TALK FAIL] T-wardens: {wid}.{fld}[0] speaks own name '{wname}' (narrator line): '{val}'"
                        )
                elif isinstance(val, list):
                    for i, ln in enumerate(val):
                        if isinstance(ln, str) and wname_lo in ln.lower():
                            failures.append(
                                f"[STORY TALK FAIL] T-wardens: {wid}.{fld}[{i}] speaks own name '{wname}' (narrator line): '{ln}'"
                            )

    # Narrator lines: keystone_lines and echo.defeat_lines
    narrator_lines = 0
    klines = doc.get("keystone_lines")
    if not isinstance(klines, list) or not klines or not all(isinstance(x, str) and x.strip() for x in klines):
        failures.append("[STORY TALK FAIL] T-wardens: narrator.keystone_lines[0] is missing or empty: ''")
    else:
        narrator_lines += len(klines)
        for i, ln in enumerate(klines):
            _check_warden_line_style(failures, "narrator", "keystone_lines", i, ln, max_line_length)

    echo_obj = doc.get("echo")
    elines = echo_obj.get("defeat_lines") if isinstance(echo_obj, dict) else None
    if not isinstance(elines, list) or not elines or not all(isinstance(x, str) and x.strip() for x in elines):
        failures.append("[STORY TALK FAIL] T-wardens: echo.defeat_lines[0] is missing or empty: ''")
    else:
        narrator_lines += len(elines)
        for i, ln in enumerate(elines):
            _check_warden_line_style(failures, "echo", "defeat_lines", i, ln, max_line_length)

    return failures, {
        "wardens": len(wardens),
        "lines": total_warden_lines,
        "narrator": narrator_lines,
    }


def check_story_talk(
    data_dir: str,
    tests_dir: str | None = None,
    *,
    roster_path: str | None = None,
    wardens_path: str | None = None,
    wardens_gd_path: str | None = None,
    leading_titles=LEADING_TITLES,
    reserved_names=RESERVED_NAMES,
    exempt_full_names=None,
    renamed_people=None,
    old_multi_word_names=OLD_MULTI_WORD_NAMES,
    reveal_phrases=None,
    max_line_length: int = MAX_LINE_LENGTH,
):
    """Run all 9 story-talk checks across every city present (and wardens.json if present). Returns (failures_list, counts_by_city)."""
    failures = []
    battle_line_failures = []
    if roster_path is None:
        roster_path = os.path.join(
            os.path.dirname(os.path.abspath(data_dir)), "config", "neighbourhoods.json"
        )
    city_slugs = _discover_city_slugs(data_dir, roster_path)
    if not city_slugs:
        return [f"[STORY TALK FAIL] no city folders found under {data_dir}"], {}

    exempt_by_city = _coerce_exempt_by_city(exempt_full_names)
    reveals_by_city = _coerce_reveals_by_city(reveal_phrases)
    renamed_by_city = _coerce_renamed_by_city(renamed_people)

    people = []  # list of (city_slug, id, full_name, source_label)
    people_by_id_by_city = {}
    all_json_docs = []  # list of (rel_label, parsed_obj, raw_text)
    quest_docs_by_city = {}
    counts_by_city = {}

    for slug in city_slugs:
        car_dir = os.path.join(data_dir, "caricature", slug)
        int_dir = os.path.join(data_dir, "interiors", slug)
        q_dir = os.path.join(data_dir, "quests", slug)
        lore_dir = os.path.join(data_dir, "lore", slug)

        city_people_count = 0
        people_by_id = {}
        map_person_ids = set()

        # 1. Outdoor caricature files
        for fp in _iter_json_files(car_dir):
            rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
            with open(fp, "r", encoding="utf-8") as f:
                raw = f.read()
            doc = json.loads(raw)
            all_json_docs.append((rel, doc, raw))
            for idx, pe in enumerate(doc.get("people", [])):
                if not isinstance(pe, dict):
                    continue
                pid = str(pe.get("id", "")).strip()
                pname = str(pe.get("name", "")).strip()
                src = f"{rel}:people[{idx}]"
                people.append((slug, pid, pname, src))
                city_people_count += 1
                if pid:
                    people_by_id[pid] = (pname, src)
                    map_person_ids.add(pid)
                for lidx, ln in enumerate(pe.get("lines", [])):
                    if isinstance(ln, str) and len(ln) > max_line_length:
                        failures.append(
                            f"[STORY TALK FAIL] T-length: {src}.lines[{lidx}] len={len(ln)} > {max_line_length}: {ln!r}"
                        )
                _check_guard_battle_lines(pe, rel, f"people[{idx}]", battle_line_failures)

        # 2. Indoor interior files
        for fp in _iter_json_files(int_dir):
            rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
            with open(fp, "r", encoding="utf-8") as f:
                raw = f.read()
            doc = json.loads(raw)
            all_json_docs.append((rel, doc, raw))
            for fidx, fl in enumerate(doc.get("floors", [])):
                if not isinstance(fl, dict):
                    continue
                for nidx, npc in enumerate(fl.get("npcs", [])):
                    if not isinstance(npc, dict):
                        continue
                    pid = str(npc.get("id", "")).strip()
                    pname = str(npc.get("name", "")).strip()
                    src = f"{rel}:floors[{fidx}].npcs[{nidx}]"
                    people.append((slug, pid, pname, src))
                    city_people_count += 1
                    if pid:
                        people_by_id[pid] = (pname, src)
                        map_person_ids.add(pid)
                    for field in ("text", "lines", "field_kit_lines"):
                        arr = npc.get(field, [])
                        if isinstance(arr, list):
                            for lidx, ln in enumerate(arr):
                                if isinstance(ln, str) and len(ln) > max_line_length:
                                    failures.append(
                                        f"[STORY TALK FAIL] T-length: {src}.{field}[{lidx}] len={len(ln)} > {max_line_length}: {ln!r}"
                                    )
                    tline = npc.get("tool_line")
                    if isinstance(tline, str) and len(tline) > max_line_length:
                        failures.append(
                            f"[STORY TALK FAIL] T-length: {src}.tool_line len={len(tline)} > {max_line_length}: {tline!r}"
                        )
                    _check_guard_battle_lines(npc, rel, f"floors[{fidx}].npcs[{nidx}]", battle_line_failures)

        # 3. Quest & camp-growth files
        quest_count = 0
        stage_lines_count = 0
        quest_docs_by_name = {}
        for fp in _iter_json_files(q_dir):
            fn = os.path.basename(fp)
            rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
            with open(fp, "r", encoding="utf-8") as f:
                raw = f.read()
            doc = json.loads(raw)
            all_json_docs.append((rel, doc, raw))
            quest_docs_by_name[fn] = doc
            if isinstance(doc, dict) and str(doc.get("kind", "")).strip().lower() in VALID_QUEST_KINDS:
                quest_count += 1
            if fn == "camp_growth.json" and isinstance(doc, dict):
                overrides = doc.get("npc_overrides", [])
                if isinstance(overrides, list):
                    stage_lines_count = len(overrides)
            for qpid, qpname, qsrc in _collect_quest_placed_people(doc, rel):
                if qpid and qpid in map_person_ids:
                    continue
                people.append((slug, qpid, qpname, qsrc))
                city_people_count += 1
                if qpid:
                    people_by_id[qpid] = (qpname, qsrc)
            for fld, ln in _iter_quest_line_entries(doc):
                if len(ln) > max_line_length:
                    failures.append(
                        f"[STORY TALK FAIL] T-length: {rel}:{fld} len={len(ln)} > {max_line_length}: {ln!r}"
                    )
            _check_quest_battle_lines(doc, rel, battle_line_failures)

        # 4. Lore files (scanned for T-accent, T-old-names, and T-battle-lines subway_lines.json)
        for fp in _iter_json_files(lore_dir):
            rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
            with open(fp, "r", encoding="utf-8") as f:
                raw = f.read()
            doc = json.loads(raw)
            all_json_docs.append((rel, doc, raw))
            if os.path.basename(fp) == "subway_lines.json":
                if not isinstance(doc, dict) or not _has_nonempty_str(doc, "line_closed"):
                    battle_line_failures.append(
                        f"[STORY TALK FAIL] T-battle-lines {rel}: top-level lacks line_closed"
                    )

        people_by_id_by_city[slug] = people_by_id
        quest_docs_by_city[slug] = quest_docs_by_name
        counts_by_city[slug] = {
            "people": city_people_count,
            "quests": quest_count,
            "stage_lines": stage_lines_count,
        }

    # --- Check 1: T-names-unique (across ALL cities combined) ---
    parsed_people = []
    for slug, pid, full_name, src in people:
        first = extract_first_name(full_name, leading_titles)
        nfirst = normalize_name(first)
        parsed_people.append((slug, pid, full_name, first, nfirst, src))
        if not nfirst:
            failures.append(f"[STORY TALK FAIL] T-names-unique: empty first name for {pid!r} ({full_name!r}) at {src}")

    for i in range(len(parsed_people)):
        _slug_a, pid_a, full_a, first_a, norm_a, src_a = parsed_people[i]
        if not norm_a:
            continue
        for j in range(i + 1, len(parsed_people)):
            _slug_b, pid_b, full_b, first_b, norm_b, src_b = parsed_people[j]
            if not norm_b:
                continue
            if is_within_one_edit(norm_a, norm_b):
                relation = "duplicate" if norm_a == norm_b else "one-letter-apart"
                failures.append(
                    f"[STORY TALK FAIL] T-names-unique: {relation} first names {first_a!r} ({full_a!r}, {src_a}) and {first_b!r} ({full_b!r}, {src_b})"
                )

    # --- Check 2: T-names-reserved (exemptions scoped per city) ---
    reserved_norm = [(r, normalize_name(r)) for r in reserved_names]
    for slug, pid, full_name, first, nfirst, src in parsed_people:
        city_exempt = exempt_by_city.get(slug, frozenset())
        if full_name in city_exempt or not nfirst:
            continue
        for res_raw, res_n in reserved_norm:
            if is_within_one_edit(nfirst, res_n):
                relation = "matches" if nfirst == res_n else "is one letter from"
                failures.append(
                    f"[STORY TALK FAIL] T-names-reserved: {full_name!r} (first={first!r}, {src}) {relation} reserved name {res_raw!r}"
                )
                break

    # --- Check 3: T-warden ---
    for _slug, pid, full_name, _first, _nfirst, src in parsed_people:
        if "warden" in full_name.lower():
            failures.append(f"[STORY TALK FAIL] T-warden: {full_name!r} at {src} contains 'Warden'")

    # --- Check 4: T-accent ---
    for rel, doc, _raw in all_json_docs:
        for fpath, val in _iter_strings(doc):
            if " " in val and UNACCENTED_RE.search(val):
                failures.append(
                    f"[STORY TALK FAIL] T-accent: {rel}:{fpath} contains unaccented 'Pokemon': {val!r}"
                )

    # --- Check 5: T-length already accumulated above ---

    # --- Check 6: T-reveal (per city, checked once each quest file exists) ---
    for slug in city_slugs:
        city_reveals = reveals_by_city.get(slug, {})
        city_qdocs = quest_docs_by_city.get(slug, {})
        for qfn in sorted(city_reveals.keys()):
            phrase = city_reveals[qfn]
            doc = city_qdocs.get(qfn)
            if doc is None:
                continue
            if not any(phrase.lower() in val.lower() for _fp, val in _iter_strings(doc)):
                failures.append(
                    f"[STORY TALK FAIL] T-reveal: {slug}/{qfn} missing required reveal phrase {phrase!r}"
                )

    # --- Check 7: T-old-names ---
    for slug in city_slugs:
        city_renamed = renamed_by_city.get(slug, ())
        people_by_id = people_by_id_by_city.get(slug, {})
        for pid, old_name, new_name in city_renamed:
            ent = people_by_id.get(pid)
            if ent is None:
                failures.append(
                    f"[STORY TALK FAIL] T-old-names: renamed person id {pid!r} (expected {new_name!r}) not found"
                )
            else:
                actual_name, src = ent
                if actual_name != new_name:
                    failures.append(
                        f"[STORY TALK FAIL] T-old-names: {pid!r} at {src} has name {actual_name!r}, expected {new_name!r} (old={old_name!r})"
                    )

    for rel, _doc, raw in all_json_docs:
        for old_mw in old_multi_word_names:
            if old_mw in raw:
                failures.append(
                    f"[STORY TALK FAIL] T-old-names: old name {old_mw!r} found in {rel}"
                )

    if tests_dir and os.path.isdir(tests_dir):
        for cur_root, dirnames, filenames in os.walk(tests_dir):
            dirnames[:] = sorted(d for d in dirnames if d != "__pycache__")
            for fn in sorted(filenames):
                _, ext = os.path.splitext(fn)
                if ext.lower() not in TEXT_SCAN_EXTS:
                    continue
                fp = os.path.join(cur_root, fn)
                rel_t = os.path.relpath(fp, tests_dir).replace(os.sep, "/")
                try:
                    with open(fp, "r", encoding="utf-8") as tf:
                        txt = tf.read()
                except UnicodeDecodeError:
                    continue
                for ln_no, line in enumerate(txt.splitlines(), 1):
                    for old_mw in old_multi_word_names:
                        if old_mw in line:
                            failures.append(
                                f"[STORY TALK FAIL] T-old-names: old name {old_mw!r} found in game/tests/{rel_t}:{ln_no}"
                            )

    # --- Check 8: T-battle-lines ---
    failures.extend(battle_line_failures)

    # --- Check 9: T-wardens (on <data-dir>/../config/wardens.json if present) ---
    wpath = wardens_path
    if wpath is None:
        wpath = os.path.join(
            os.path.dirname(os.path.abspath(data_dir)), "config", "wardens.json"
        )
    w_fails, _w_counts = check_wardens_talk(
        wpath, wardens_gd_path=wardens_gd_path, max_line_length=max_line_length
    )
    failures.extend(w_fails)

    return failures, counts_by_city


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Validate story-talk contract for every city present.")
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser.add_argument(
        "--data-dir",
        default=os.path.join(repo_root, "game", "data"),
        help="Path to game/data directory (default: repo game/data).",
    )
    parser.add_argument(
        "--tests-dir",
        default=os.path.join(repo_root, "game", "tests"),
        help="Path to game/tests directory (default: repo game/tests).",
    )
    parser.add_argument(
        "--roster",
        default=None,
        help="Optional path to neighbourhoods.json for city output order.",
    )
    parser.add_argument(
        "--no-tests-scan",
        action="store_true",
        help="Skip scanning game/tests/ for old multi-word names.",
    )
    args = parser.parse_args(argv)

    tests_dir = None if args.no_tests_scan else args.tests_dir
    failures, counts_by_city = check_story_talk(args.data_dir, tests_dir, roster_path=args.roster)
    if failures:
        for line in failures:
            print(line)
        return 1
    for slug, counts in counts_by_city.items():
        print(
            f"[STORY TALK OK] city:{slug} people={counts['people']} quests={counts['quests']} stage_lines={counts['stage_lines']}"
        )
    wpath = os.path.join(os.path.dirname(os.path.abspath(args.data_dir)), "config", "wardens.json")
    _wf, wcounts = check_wardens_talk(wpath)
    if wcounts is not None:
        print(
            f"[STORY TALK OK] wardens={wcounts['wardens']} lines={wcounts['lines']} narrator={wcounts['narrator']}"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
