#!/usr/bin/env python3
"""
tools/check_no_pokemon_names.py — Local Public-Repo Nintendo Name Guard (Item 89 / F113, Item 170a / F158, Item 170b / Decision 128).

Three-pass guard against the player's local data cache (`user://rom_cache/text/en/{species,moves,abilities,items}.json`):
  - Pass 1 (exact-case whole-word): every species name, every multi-word/special move, ability,
    and item name, and the case-insensitive F121 character name.
  - Pass 2 (lowercase token & tracked path, Item 170a / F158): every species name (including
    multi-part species names as consecutive token runs) and the F121 character name, across
    every scanned file's text (lowercase, accent-stripped, camelCase-split, non-alphanumeric-split)
    and every tracked path (each folder name and file stem without extension).
  - Pass 3 (multi-word lowercase & tracked path, Item 170b / Decision 128): every move, ability,
    and item name with two or more tokens (without the special-character filter, precedence
    move > ability > item by ascending numeric id), matched longest-first only when consecutive
    tokens are joined exclusively by characters in `MULTIWORD_JOIN_CHARS` across scanned file text
    (after Pass 1 masking, skipping `MULTIWORD_FROZEN_FIXTURES`), tracked paths, and commit messages.

Also supports `--message-file <path>` (for `.githooks/commit-msg`) running all three passes over
one file's text.

If no local data cache is present (e.g. on CI runners), prints
`[NAME GUARD SKIPPED] no data cache` and exits 0.
"""

import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys
import unicodedata

SCANNED_EXTENSIONS = {".gd", ".py", ".json", ".tscn", ".dart", ".yml", ".cfg", ".md"}
SPECIAL_CHARS = set(" -'’.")
MULTIWORD_JOIN_CHARS = set(" -_.'’")
# Frozen battle-oracle recordings: they are the battle oracle's recorded output,
# tied to the generator that wrote them by generator_sha256 (game/tests/battle_parity_test.gd:431-433),
# so editing them by hand would make them disagree with what that generator writes (Decision 128).
MULTIWORD_FROZEN_FIXTURES = frozenset({
    "game/tests/fixtures/battle_parity_gen8/slice2.json",
    "game/tests/fixtures/battle_parity_gen8/slice6b.json",
    "game/tests/fixtures/battle_parity_gen8/slice11a.json",
})
# Forbidden Nintendo protagonist name (F121), hex-encoded so the name never appears literally in the repo.
FORBIDDEN_CHARACTER_NAMES = {
    bytes.fromhex("6272656e64616e").decode("ascii"): ("character", "gen3-protagonist"),
}

_CAMEL_LOWER_UPPER_RE = re.compile(r"([a-z0-9])([A-Z])")
_CAMEL_ACRONYM_RE = re.compile(r"([A-Z]+)([A-Z][a-z])")
_ALNUM_TOKEN_RE = re.compile(r"[a-z0-9]+")

_GODOT_USER_DIR_MOD = None


def _get_godot_user_dir_module():
    global _GODOT_USER_DIR_MOD
    if _GODOT_USER_DIR_MOD is None:
        mod_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "godot_user_dir.py")
        spec = importlib.util.spec_from_file_location("_tenth_spring_godot_user_dir", mod_path)
        if spec is None or spec.loader is None:
            raise RuntimeError(f"Unable to load {mod_path}")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _GODOT_USER_DIR_MOD = mod
    return _GODOT_USER_DIR_MOD


def get_godot_user_dir(project_godot_path=None):
    """Computes Godot user data directory from game/project.godot's config/name."""
    if project_godot_path is None:
        repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        project_godot_path = os.path.join(repo_root, "game", "project.godot")
    return _get_godot_user_dir_module().get_godot_user_dir(project_godot_path)


def is_special_name(name):
    """Returns True if name contains space, hyphen, apostrophe, period, or non-ASCII letter."""
    for ch in name:
        if ch in SPECIAL_CHARS or ord(ch) > 127:
            return True
    return False


def strip_accents(text):
    """Strips diacritics/combining marks (e.g. accented letters -> ASCII base)."""
    return "".join(
        ch for ch in unicodedata.normalize("NFKD", text)
        if not unicodedata.combining(ch)
    )


def tokenize_with_gaps(text):
    """
    Tokenizes text like tokenize_lowercase and returns (tokens, gap_joined) where
    gap_joined[i] is True iff every character between token i and token i+1 in the
    accent-stripped, camelCase-split, lowercased string is in MULTIWORD_JOIN_CHARS.
    """
    s = strip_accents(text)
    s = _CAMEL_LOWER_UPPER_RE.sub(r"\1 \2", s)
    s = _CAMEL_ACRONYM_RE.sub(r"\1 \2", s)
    s = s.lower()
    matches = list(_ALNUM_TOKEN_RE.finditer(s))
    tokens = tuple(m.group(0) for m in matches)
    gap_joined = tuple(
        all(ch in MULTIWORD_JOIN_CHARS for ch in s[matches[i].end() : matches[i + 1].start()])
        for i in range(len(matches) - 1)
    )
    return tokens, gap_joined


def tokenize_lowercase(text):
    """
    Tokenizes text for Pass 2 and Pass 3:
      1. strip accents;
      2. split camelCase (aB -> a B, ABc -> A Bc);
      3. lowercase;
      4. split on every non-alphanumeric character (_, -, ., ', :, spaces, etc.).
    """
    return tokenize_with_gaps(text)[0]


def load_forbidden_names(cache_dir):
    """
    Loads forbidden names from <cache_dir>/text/en/{species,moves,abilities,items}.json.
    Returns (dict[name -> (kind, id_str)], cache_found: bool).
    """
    text_dir = os.path.join(cache_dir, "text", "en")
    species_path = os.path.join(text_dir, "species.json")
    if not os.path.isfile(species_path):
        return {}, False

    names = {}
    with open(species_path, "r", encoding="utf-8") as fh:
        sp_doc = json.load(fh)
    if isinstance(sp_doc, dict):
        for sid, raw_name in sp_doc.items():
            s = str(raw_name).strip()
            if s:
                names[s] = ("species", str(sid))

    for kind in ("moves", "abilities", "items"):
        kpath = os.path.join(text_dir, f"{kind}.json")
        if not os.path.isfile(kpath):
            continue
        with open(kpath, "r", encoding="utf-8") as fh:
            kdoc = json.load(fh)
        if not isinstance(kdoc, dict):
            continue
        kind_sing = "ability" if kind == "abilities" else kind[:-1]
        for kid, raw_name in kdoc.items():
            s = str(raw_name).strip()
            if s and is_special_name(s) and s not in names:
                names[s] = (kind_sing, str(kid))

    return names, True


def load_multiword_index(cache_dir):
    """
    Loads Pass 3 multi-word index from <cache_dir>/text/en/{moves,abilities,items}.json
    without the is_special_name filter, keeping names with >= 2 tokens.
    Precedence on token collision: move > ability > item, each by ascending numeric id.
    Returns (tok_map: dict[tuple[str,...] -> (kind, id_str)], max_len: int).
    """
    text_dir = os.path.join(cache_dir, "text", "en")
    tok_map = {}
    max_len = 0
    for kind, kind_sing in (("moves", "move"), ("abilities", "ability"), ("items", "item")):
        kpath = os.path.join(text_dir, f"{kind}.json")
        if not os.path.isfile(kpath):
            continue
        with open(kpath, "r", encoding="utf-8") as fh:
            kdoc = json.load(fh)
        if not isinstance(kdoc, dict):
            continue
        ordered = sorted(
            kdoc.items(),
            key=lambda kv: (int(kv[0]) if str(kv[0]).isdigit() else 999999, str(kv[0])),
        )
        for kid, raw_name in ordered:
            s = str(raw_name).strip()
            if not s:
                continue
            toks = tokenize_lowercase(s)
            if len(toks) < 2:
                continue
            if toks not in tok_map:
                tok_map[toks] = (kind_sing, str(kid))
                if len(toks) > max_len:
                    max_len = len(toks)
    return tok_map, max_len


def load_allowlist(allow_path):
    """Loads exact allowlisted phrases (one per line, # comments ignored)."""
    phrases = []
    if not allow_path or not os.path.isfile(allow_path):
        return phrases
    with open(allow_path, "r", encoding="utf-8") as fh:
        for line in fh:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            phrases.append(s)
    phrases.sort(key=len, reverse=True)
    return phrases


def load_tokens_allowlist(tokens_allow_path):
    """Loads single lowercase tokens allowed in Pass 2 (one per line, optional # reason)."""
    tokens = set()
    if not tokens_allow_path or not os.path.isfile(tokens_allow_path):
        return tokens
    with open(tokens_allow_path, "r", encoding="utf-8") as fh:
        for raw_line in fh:
            body = raw_line.split("#", 1)[0].strip()
            if not body:
                continue
            toks = tokenize_lowercase(body)
            if len(toks) == 1:
                tokens.add(toks[0])
    return tokens


def _trie_to_regex(node):
    """Converts a prefix trie dict into a compact, fast regex pattern."""
    end_marker = "" in node
    children = [(ch, sub) for ch, sub in sorted(node.items()) if ch != ""]
    if not children:
        return ""
    alts = []
    single_chars = []
    for ch, sub in children:
        sub_rx = _trie_to_regex(sub)
        if sub_rx == "" and "" in sub and len(sub) == 1:
            single_chars.append(re.escape(ch))
        else:
            alts.append(re.escape(ch) + sub_rx)
    if single_chars:
        if len(single_chars) == 1:
            alts.append(single_chars[0])
        else:
            alts.append("[" + "".join(single_chars) + "]")
    body = alts[0] if len(alts) == 1 else "(?:" + "|".join(alts) + ")"
    if end_marker:
        if body.startswith("(?:") and body.endswith(")"):
            return body + "?"
        return "(?:" + body + ")?"
    return body


def _build_trie_pattern(words):
    root = {}
    for w in words:
        cur = root
        for ch in w:
            cur = cur.setdefault(ch, {})
        cur[""] = None
    return _trie_to_regex(root)


def compile_name_matchers(names_dict):
    """
    Compiles fast Trie-based case-sensitive whole-word regexes grouped by (starts_word, ends_word)
    so names with trailing punctuation/symbols (e.g. periods or gender signs) match cleanly.
    """
    buckets = {
        (True, True): [],
        (True, False): [],
        (False, True): [],
        (False, False): [],
    }
    for name in sorted(names_dict.keys()):
        sw = name[0].isalnum() or name[0] == "_"
        ew = name[-1].isalnum() or name[-1] == "_"
        buckets[(sw, ew)].append(name)

    matchers = []
    for (sw, ew), words in buckets.items():
        if not words:
            continue
        left = r"(?<![A-Za-z0-9_])" if sw else ""
        right = r"(?![A-Za-z0-9_])" if ew else ""
        pattern = left + _build_trie_pattern(words) + right
        matchers.append(re.compile(pattern))
    if FORBIDDEN_CHARACTER_NAMES:
        ci_pat = r"(?<![A-Za-z0-9_])" + _build_trie_pattern(sorted(FORBIDDEN_CHARACTER_NAMES.keys())) + r"(?![A-Za-z0-9_])"
        matchers.append(re.compile(ci_pat, re.IGNORECASE))
    return matchers


def compile_lowercase_index(names_dict):
    """
    Compiles Pass 2 lowercase token lookup for all species names (single- and multi-part)
    and forbidden character names. Returns (tok_map: dict[tuple[str,...] -> (kind, id_str)], max_len: int).
    """
    entries = []
    for raw_name, (kind, obj_id) in names_dict.items():
        if kind != "species":
            continue
        entries.append((0, int(obj_id) if obj_id.isdigit() else 999999, obj_id, raw_name, kind))
    for raw_name, (kind, obj_id) in sorted(FORBIDDEN_CHARACTER_NAMES.items()):
        entries.append((1, 999999, obj_id, raw_name, kind))
    entries.sort()

    tok_map = {}
    max_len = 0
    for _, _, obj_id, raw_name, kind in entries:
        toks = tokenize_lowercase(raw_name)
        if not toks:
            continue
        if toks not in tok_map:
            tok_map[toks] = (kind, obj_id)
            if len(toks) > max_len:
                max_len = len(toks)
    return tok_map, max_len


def mask_allowlisted(line, allow_phrases):
    """Replaces allowlisted phrases with spaces of equal length."""
    masked = line
    for phrase in allow_phrases:
        if phrase in masked:
            masked = masked.replace(phrase, " " * len(phrase))
    return masked


def _mask_spans(line, spans):
    if not spans:
        return line
    chars = list(line)
    for start, end in spans:
        for idx in range(start, min(end, len(chars))):
            chars[idx] = " "
    return "".join(chars)


def scan_tokens_lowercase(tokens, lower_index, allow_tokens):
    """Matches token runs longest-first against lower_index, respecting single-token allowlist."""
    tok_map, max_len = lower_index
    if not tokens or not tok_map or max_len <= 0:
        return []
    hits = []
    i = 0
    n = len(tokens)
    while i < n:
        matched = None
        limit = min(max_len, n - i)
        for length in range(limit, 0, -1):
            sub = tokens[i : i + length]
            if sub in tok_map:
                if length == 1 and sub[0] in allow_tokens:
                    continue
                matched = (length, tok_map[sub])
                break
        if matched is not None:
            length, (kind, obj_id) = matched
            hits.append((kind, obj_id))
            i += length
        else:
            i += 1
    return hits


def scan_tokens_multiword(tokens, gap_joined, multiword_index):
    """Matches joined >=2-token runs longest-first against multiword_index."""
    tok_map, max_len = multiword_index
    if not tokens or len(tokens) < 2 or not tok_map or max_len < 2:
        return []
    hits = []
    i = 0
    n = len(tokens)
    while i < n:
        matched = None
        limit = min(max_len, n - i)
        for length in range(limit, 1, -1):
            sub = tokens[i : i + length]
            if sub in tok_map and all(gap_joined[i : i + length - 1]):
                matched = (length, tok_map[sub])
                break
        if matched is not None:
            length, (kind, obj_id) = matched
            hits.append((kind, obj_id))
            i += length
        else:
            i += 1
    return hits


def scan_text(
    rel_path,
    text,
    matchers,
    names_dict,
    allow_phrases,
    lower_index=None,
    allow_tokens=None,
    multiword_index=None,
):
    """
    Scans a file's text line-by-line with Pass 1 (exact-case), Pass 2 (lowercase tokens),
    and Pass 3 (joined multi-word move/ability/item tokens unless in MULTIWORD_FROZEN_FIXTURES).
    Returns list of (rel_path, line_no, kind, id_str, mode) where mode is None, 'lowercase', or 'multiword'.
    """
    if allow_tokens is None:
        allow_tokens = set()
    norm = rel_path.replace("\\", "/")
    scan_mw = multiword_index is not None and norm not in MULTIWORD_FROZEN_FIXTURES
    hits = []
    for line_no, raw_line in enumerate(text.splitlines(), 1):
        line = mask_allowlisted(raw_line, allow_phrases)
        found_on_line = []
        matched_spans = []
        for rx in matchers:
            for m in rx.finditer(line):
                matched = m.group(0)
                if matched in names_dict:
                    kind, obj_id = names_dict[matched]
                else:
                    kind, obj_id = FORBIDDEN_CHARACTER_NAMES.get(matched.lower(), ("unknown", "?"))
                found_on_line.append((m.start(), kind, obj_id))
                matched_spans.append((m.start(), m.end()))
        found_on_line.sort(key=lambda x: x[0])
        for _, kind, obj_id in found_on_line:
            hits.append((rel_path, line_no, kind, obj_id, None))

        if lower_index is not None or scan_mw:
            rem_line = _mask_spans(line, matched_spans)
            if lower_index is not None:
                toks = tokenize_lowercase(rem_line)
                for kind, obj_id in scan_tokens_lowercase(toks, lower_index, allow_tokens):
                    hits.append((rel_path, line_no, kind, obj_id, "lowercase"))
            if scan_mw:
                mw_toks, gap_joined = tokenize_with_gaps(rem_line)
                for kind, obj_id in scan_tokens_multiword(mw_toks, gap_joined, multiword_index):
                    hits.append((rel_path, line_no, kind, obj_id, "multiword"))
    return hits


def scan_path(rel_path, lower_index, allow_phrases, allow_tokens, multiword_index=None):
    """Scans each folder name and file stem (without extension) of a tracked path."""
    norm = rel_path.replace("\\", "/")
    if norm == "docs" or norm.startswith("docs/"):
        return []
    parts = norm.split("/")
    stem, _ = os.path.splitext(parts[-1])
    segments = parts[:-1] + [stem]
    scan_mw = multiword_index is not None and norm not in MULTIWORD_FROZEN_FIXTURES
    hits = []
    for seg in segments:
        masked = mask_allowlisted(seg, allow_phrases)
        toks = tokenize_lowercase(masked)
        for kind, obj_id in scan_tokens_lowercase(toks, lower_index, allow_tokens):
            hits.append((rel_path, None, kind, obj_id, "path"))
        if scan_mw:
            mw_toks, gap_joined = tokenize_with_gaps(masked)
            for kind, obj_id in scan_tokens_multiword(mw_toks, gap_joined, multiword_index):
                hits.append((rel_path, None, kind, obj_id, "path"))
    return hits


def is_non_docs_path(rel_path):
    norm = rel_path.replace("\\", "/")
    return not (norm == "docs" or norm.startswith("docs/"))


def should_scan_path(rel_path):
    norm = rel_path.replace("\\", "/")
    if not is_non_docs_path(norm):
        return False
    _, ext = os.path.splitext(norm)
    return ext.lower() in SCANNED_EXTENSIONS


def list_tracked_paths(repo_root, staged=False, rev=None):
    if staged:
        cmd = ["git", "diff", "--cached", "--name-only", "--diff-filter=d", "-z"]
    elif rev:
        cmd = ["git", "ls-tree", "-r", "--name-only", "-z", rev]
    else:
        cmd = ["git", "ls-files", "-z"]
    res = subprocess.run(cmd, cwd=repo_root, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
    paths = [p for p in res.stdout.decode("utf-8", errors="surrogateescape").split("\0") if p]
    return sorted(p for p in paths if is_non_docs_path(p))


def list_target_files(repo_root, staged=False, rev=None):
    return [p for p in list_tracked_paths(repo_root, staged=staged, rev=rev) if should_scan_path(p)]


def read_target_text(repo_root, rel_path, staged=False, rev=None):
    if staged:
        res = subprocess.run(
            ["git", "show", f":{rel_path}"],
            cwd=repo_root, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False
        )
        if res.returncode != 0:
            return None
        return res.stdout.decode("utf-8", errors="replace")
    if rev:
        res = subprocess.run(
            ["git", "show", f"{rev}:{rel_path}"],
            cwd=repo_root, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False
        )
        if res.returncode != 0:
            return None
        return res.stdout.decode("utf-8", errors="replace")
    full_path = os.path.join(repo_root, rel_path)
    if not os.path.isfile(full_path):
        return None
    with open(full_path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read()


def run_guard(
    repo_root,
    cache_dir,
    allow_path,
    staged=False,
    rev=None,
    tokens_allow_path=None,
    message_file=None,
):
    names_dict, found = load_forbidden_names(cache_dir)
    if not found:
        return {"status": "skipped", "scanned": 0, "hits": []}
    allow_phrases = load_allowlist(allow_path)
    allow_tokens = load_tokens_allowlist(tokens_allow_path)
    matchers = compile_name_matchers(names_dict)
    lower_index = compile_lowercase_index(names_dict)
    multiword_index = load_multiword_index(cache_dir)

    if message_file is not None:
        with open(message_file, "r", encoding="utf-8", errors="replace") as fh:
            txt = fh.read()
        hits = scan_text(
            message_file,
            txt,
            matchers,
            names_dict,
            allow_phrases,
            lower_index=lower_index,
            allow_tokens=allow_tokens,
            multiword_index=multiword_index,
        )
        return {"status": "fail" if hits else "ok", "scanned": 1, "hits": hits}

    all_paths = list_tracked_paths(repo_root, staged=staged, rev=rev)
    all_hits = []
    scanned = 0
    for rel_path in all_paths:
        all_hits.extend(
            scan_path(
                rel_path,
                lower_index,
                allow_phrases,
                allow_tokens,
                multiword_index=multiword_index,
            )
        )
        if not should_scan_path(rel_path):
            continue
        txt = read_target_text(repo_root, rel_path, staged=staged, rev=rev)
        if txt is None:
            continue
        scanned += 1
        all_hits.extend(
            scan_text(
                rel_path,
                txt,
                matchers,
                names_dict,
                allow_phrases,
                lower_index=lower_index,
                allow_tokens=allow_tokens,
                multiword_index=multiword_index,
            )
        )
    return {"status": "fail" if all_hits else "ok", "scanned": scanned, "hits": all_hits}


def main():
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser(description="Local guard against committed Pokemon names.")
    parser.add_argument("--staged", action="store_true", help="Scan staged git blobs instead of working tree.")
    parser.add_argument("--rev", default=None, help="Scan tracked files at a specific git revision.")
    parser.add_argument(
        "--message-file",
        default=None,
        help="Run all three passes over a single message file's text (for commit-msg hook).",
    )
    parser.add_argument(
        "--cache-dir",
        default=None,
        help="Path to local rom_cache directory containing text/en/*.json."
    )
    parser.add_argument(
        "--allowlist",
        default=os.path.join(repo_root, "tools", "name_guard_allow.txt"),
        help="Path to exact-phrase allowlist file."
    )
    parser.add_argument(
        "--tokens-allowlist",
        default=os.path.join(repo_root, "tools", "name_guard_tokens_allow.txt"),
        help="Path to single-token allowlist file for the lowercase pass."
    )
    parser.add_argument(
        "--repo-root",
        default=repo_root,
        help="Repository root directory (defaults to this script's parent repo)."
    )
    args = parser.parse_args()
    cache_dir = args.cache_dir
    if cache_dir is None:
        project_godot_path = os.path.join(args.repo_root, "game", "project.godot")
        cache_dir = os.path.join(get_godot_user_dir(project_godot_path), "rom_cache")

    result = run_guard(
        args.repo_root,
        cache_dir,
        args.allowlist,
        staged=args.staged,
        rev=args.rev,
        tokens_allow_path=args.tokens_allowlist,
        message_file=args.message_file,
    )
    if result["status"] == "skipped":
        print("[NAME GUARD SKIPPED] no data cache")
        sys.exit(0)
    if result["status"] == "ok":
        print(f"[NAME GUARD OK] scanned {result['scanned']} files")
        sys.exit(0)
    for rel_path, line_no, kind, obj_id, mode in result["hits"]:
        if mode == "path":
            print(f"[NAME GUARD FAIL] {rel_path} ({kind} #{obj_id}, path)")
        elif mode in ("lowercase", "multiword"):
            print(f"[NAME GUARD FAIL] {rel_path}:{line_no} ({kind} #{obj_id}, {mode})")
        else:
            print(f"[NAME GUARD FAIL] {rel_path}:{line_no} ({kind} #{obj_id})")
    file_count = len({h[0] for h in result["hits"]})
    print(f"[NAME GUARD FAIL] {len(result['hits'])} hit(s) in {file_count} file(s) (scanned {result['scanned']} files)")
    sys.exit(1)


if __name__ == "__main__":
    main()
