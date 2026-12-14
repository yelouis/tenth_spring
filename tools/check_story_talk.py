#!/usr/bin/env python3
"""Story-talk contract validator for Washington DC (Item 168 / M229 / F157).

Reads ONLY game/data/ and game/tests/ (never docs/; standing constraint 18).
Prints `[STORY TALK OK] people=<n> quests=<n> stage_lines=<n>` on pass,
or one deterministic failure line per violation and exits 1.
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
    # Survivors of other cities
    "Theo",
    "Iris",
    "Ned",
    "Priya",
    "Benny",
    "Dorota",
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

EXEMPT_FULL_NAMES = frozenset(
    (
        "Theo Vasquez",
        "Dot Halloran",
        "Lock-Keeper Sam",
        "Ada Lindqvist",
        "Marcus Bell",
        "Owen Bell",
    )
)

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

REVEAL_PHRASES = {
    "main_capitol_hill.json": "rooms nobody visits fade first",
    "main_national_mall.json": "the Green Tide's edge",
    "main_tidal_basin.json": "tenth bloom",
    "main_dupont_circle.json": "never grew wild",
    "main_union_station.json": "doors open and nobody aboard",
    "main_georgetown.json": "wall of green",
    "main_woodley_park.json": "the ones that chose to",
    "main_lincoln_memorial.json": "fight fairly",
}

VALID_QUEST_KINDS = frozenset(("main", "truth", "key_item", "side"))
TEXT_SCAN_EXTS = frozenset((".gd", ".py", ".json", ".tscn", ".txt", ".cfg"))
UNACCENTED_RE = re.compile(r"pokemon", re.IGNORECASE)
TRAILING_THE_RE = re.compile(r"\s+the\s+\S+$")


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


def check_story_talk(
    data_dir: str,
    tests_dir: str | None = None,
    *,
    leading_titles=LEADING_TITLES,
    reserved_names=RESERVED_NAMES,
    exempt_full_names=EXEMPT_FULL_NAMES,
    renamed_people=RENAMED_PEOPLE,
    old_multi_word_names=OLD_MULTI_WORD_NAMES,
    reveal_phrases=REVEAL_PHRASES,
    max_line_length: int = MAX_LINE_LENGTH,
):
    """Run all 7 story-talk checks. Returns (failures_list, counts_dict)."""
    failures = []
    dc_car_dir = os.path.join(data_dir, "caricature", "washington-dc")
    dc_int_dir = os.path.join(data_dir, "interiors", "washington-dc")
    dc_q_dir = os.path.join(data_dir, "quests", "washington-dc")
    dc_lore_dir = os.path.join(data_dir, "lore", "washington-dc")

    people = []  # list of (id, full_name, source_label)
    people_by_id = {}
    map_person_ids = set()
    dc_json_docs = []  # list of (rel_label, parsed_obj, raw_text)

    # 1. Outdoor DC caricature files
    for fp in _iter_json_files(dc_car_dir):
        rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
        with open(fp, "r", encoding="utf-8") as f:
            raw = f.read()
        doc = json.loads(raw)
        dc_json_docs.append((rel, doc, raw))
        for idx, pe in enumerate(doc.get("people", [])):
            if not isinstance(pe, dict):
                continue
            pid = str(pe.get("id", "")).strip()
            pname = str(pe.get("name", "")).strip()
            src = f"{rel}:people[{idx}]"
            people.append((pid, pname, src))
            if pid:
                people_by_id[pid] = (pname, src)
                map_person_ids.add(pid)
            for lidx, ln in enumerate(pe.get("lines", [])):
                if isinstance(ln, str) and len(ln) > max_line_length:
                    failures.append(
                        f"[STORY TALK FAIL] T-length: {src}.lines[{lidx}] len={len(ln)} > {max_line_length}: {ln!r}"
                    )

    # 2. Indoor DC interior files
    for fp in _iter_json_files(dc_int_dir):
        rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
        with open(fp, "r", encoding="utf-8") as f:
            raw = f.read()
        doc = json.loads(raw)
        dc_json_docs.append((rel, doc, raw))
        for fidx, fl in enumerate(doc.get("floors", [])):
            if not isinstance(fl, dict):
                continue
            for nidx, npc in enumerate(fl.get("npcs", [])):
                if not isinstance(npc, dict):
                    continue
                pid = str(npc.get("id", "")).strip()
                pname = str(npc.get("name", "")).strip()
                src = f"{rel}:floors[{fidx}].npcs[{nidx}]"
                people.append((pid, pname, src))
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

    # 3. Quest & camp-growth files
    quest_count = 0
    stage_lines_count = 0
    quest_docs_by_name = {}
    for fp in _iter_json_files(dc_q_dir):
        fn = os.path.basename(fp)
        rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
        with open(fp, "r", encoding="utf-8") as f:
            raw = f.read()
        doc = json.loads(raw)
        dc_json_docs.append((rel, doc, raw))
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
            people.append((qpid, qpname, qsrc))
            if qpid:
                people_by_id[qpid] = (qpname, qsrc)
        for fld, ln in _iter_quest_line_entries(doc):
            if len(ln) > max_line_length:
                failures.append(
                    f"[STORY TALK FAIL] T-length: {rel}:{fld} len={len(ln)} > {max_line_length}: {ln!r}"
                )

    # 4. Lore files (scanned for T-accent and T-old-names)
    for fp in _iter_json_files(dc_lore_dir):
        rel = os.path.relpath(fp, data_dir).replace(os.sep, "/")
        with open(fp, "r", encoding="utf-8") as f:
            raw = f.read()
        doc = json.loads(raw)
        dc_json_docs.append((rel, doc, raw))

    # --- Check 1: T-names-unique ---
    parsed_people = []
    for pid, full_name, src in people:
        first = extract_first_name(full_name, leading_titles)
        nfirst = normalize_name(first)
        parsed_people.append((pid, full_name, first, nfirst, src))
        if not nfirst:
            failures.append(f"[STORY TALK FAIL] T-names-unique: empty first name for {pid!r} ({full_name!r}) at {src}")

    for i in range(len(parsed_people)):
        pid_a, full_a, first_a, norm_a, src_a = parsed_people[i]
        if not norm_a:
            continue
        for j in range(i + 1, len(parsed_people)):
            pid_b, full_b, first_b, norm_b, src_b = parsed_people[j]
            if not norm_b:
                continue
            if is_within_one_edit(norm_a, norm_b):
                relation = "duplicate" if norm_a == norm_b else "one-letter-apart"
                failures.append(
                    f"[STORY TALK FAIL] T-names-unique: {relation} first names {first_a!r} ({full_a!r}, {src_a}) and {first_b!r} ({full_b!r}, {src_b})"
                )

    # --- Check 2: T-names-reserved ---
    reserved_norm = [(r, normalize_name(r)) for r in reserved_names]
    exempt_set = set(exempt_full_names)
    for pid, full_name, first, nfirst, src in parsed_people:
        if full_name in exempt_set or not nfirst:
            continue
        for res_raw, res_n in reserved_norm:
            if is_within_one_edit(nfirst, res_n):
                relation = "matches" if nfirst == res_n else "is one letter from"
                failures.append(
                    f"[STORY TALK FAIL] T-names-reserved: {full_name!r} (first={first!r}, {src}) {relation} reserved name {res_raw!r}"
                )
                break

    # --- Check 3: T-warden ---
    for pid, full_name, _first, _nfirst, src in parsed_people:
        if "warden" in full_name.lower():
            failures.append(f"[STORY TALK FAIL] T-warden: {full_name!r} at {src} contains 'Warden'")

    # --- Check 4: T-accent ---
    for rel, doc, _raw in dc_json_docs:
        for fpath, val in _iter_strings(doc):
            if " " in val and UNACCENTED_RE.search(val):
                failures.append(
                    f"[STORY TALK FAIL] T-accent: {rel}:{fpath} contains unaccented 'Pokemon': {val!r}"
                )

    # --- Check 5: T-length already accumulated above ---

    # --- Check 6: T-reveal ---
    for qfn in sorted(reveal_phrases.keys()):
        phrase = reveal_phrases[qfn]
        doc = quest_docs_by_name.get(qfn)
        if doc is None:
            failures.append(f"[STORY TALK FAIL] T-reveal: missing main quest file {qfn}")
            continue
        if not any(phrase in val for _fp, val in _iter_strings(doc)):
            failures.append(
                f"[STORY TALK FAIL] T-reveal: {qfn} missing required reveal phrase {phrase!r}"
            )

    # --- Check 7: T-old-names ---
    for pid, old_name, new_name in renamed_people:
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

    for rel, _doc, raw in dc_json_docs:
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

    counts = {
        "people": len(people),
        "quests": quest_count,
        "stage_lines": stage_lines_count,
    }
    return failures, counts


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Validate Washington DC story-talk contract.")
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
        "--no-tests-scan",
        action="store_true",
        help="Skip scanning game/tests/ for old multi-word names.",
    )
    args = parser.parse_args(argv)

    tests_dir = None if args.no_tests_scan else args.tests_dir
    failures, counts = check_story_talk(args.data_dir, tests_dir)
    if failures:
        for line in failures:
            print(line)
        return 1
    print(
        f"[STORY TALK OK] people={counts['people']} quests={counts['quests']} stage_lines={counts['stage_lines']}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
