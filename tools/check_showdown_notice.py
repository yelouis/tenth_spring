#!/usr/bin/env python3
"""tools/check_showdown_notice.py: every file translated from Showdown carries its MIT notice (F167).

Standing constraint 26 (Decision 85): Pokémon Showdown is MIT-licensed, and every
file translated from it starts with the one-line notice in NOTICE. A tracked game
or tool file that cites Showdown's source (`sim/` or `data/` followed by a `.ts`
file name, as `sim/battle.ts:123`) is a translation. Tests are not: they cite
Showdown's lines as the reference for their vectors.

The rule had no check, and `game/battle/battle_random.gd` went without the notice
from Item 94 (`c415584`) until F167.

Modes:
  (default)       every tracked file
  --staged        the files staged for commit (the pre-commit hook)
  --rev <commit>  every file in that commit's tree

Prints `[SHOWDOWN NOTICE OK] translated=<n>` and exits 0, or prints one
`[SHOWDOWN NOTICE FAIL]` line per file that misses the notice, naming the line
to add, and exits 1. Reads no file under docs/ (standing constraint 18).
"""

import argparse
import os
import re
import subprocess
import sys

NOTICE = "# Translated from Pokémon Showdown (MIT); see CREDITS.md."
CITE_RE = re.compile(r"\b(?:sim|data)/[A-Za-z0-9_./-]*\.ts\b")
SCANNED_SUFFIXES = (".gd", ".py")
SELF_PATHS = frozenset({
    "tools/check_showdown_notice.py",
    "tools/test_check_showdown_notice.py",
})


def is_in_scope(rel_path):
    """A tracked .gd or .py file that isn't a test and isn't this check."""
    rel_path = rel_path.replace(os.sep, "/")
    if rel_path in SELF_PATHS or not rel_path.endswith(SCANNED_SUFFIXES):
        return False
    if rel_path.startswith("docs/") or rel_path.startswith("game/tests/"):
        return False
    if os.path.basename(rel_path).startswith("test_"):
        return False
    return True


def first_citation(text):
    """(line number, cited Showdown file) of the first citation, or None."""
    for line_no, line in enumerate(text.splitlines(), 1):
        match = CITE_RE.search(line)
        if match:
            return line_no, match.group(0)
    return None


def notice_line_index(lines):
    """The line the notice must be on: the first, or the second after a shebang."""
    if lines and lines[0].startswith("#!"):
        return 1
    return 0


def check_text(rel_path, text):
    """Return the failure line for one file, or None when it passes."""
    citation = first_citation(text)
    if citation is None:
        return None
    lines = text.lstrip("﻿").splitlines()
    idx = notice_line_index(lines)
    if idx < len(lines) and lines[idx].strip() == NOTICE:
        return None
    line_no, cited = citation
    found = lines[idx].strip() if idx < len(lines) else ""
    where = "line 2 (after the shebang)" if idx == 1 else "line 1"
    return (
        f"[SHOWDOWN NOTICE FAIL] {rel_path}:{line_no} cites Showdown's {cited}, "
        f"but {where} is {found!r}. Add this as {where}: {NOTICE} "
        f"(standing constraint 26, F167)"
    )


def _git(repo_root, args):
    res = subprocess.run(
        ["git"] + args, cwd=repo_root,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    return res.returncode, res.stdout


def list_paths(repo_root, staged=False, rev=None):
    if staged:
        args = ["diff", "--cached", "--name-only", "--diff-filter=d", "-z"]
    elif rev:
        args = ["ls-tree", "-r", "--name-only", "-z", rev]
    else:
        args = ["ls-files", "-z"]
    code, out = _git(repo_root, args)
    if code != 0:
        raise RuntimeError(f"git {' '.join(args)} failed in {repo_root}")
    paths = [p for p in out.decode("utf-8", errors="surrogateescape").split("\0") if p]
    return sorted(p for p in paths if is_in_scope(p))


def read_text(repo_root, rel_path, staged=False, rev=None):
    if staged or rev:
        spec = f":{rel_path}" if staged else f"{rev}:{rel_path}"
        code, out = _git(repo_root, ["show", spec])
        return out.decode("utf-8", errors="replace") if code == 0 else None
    full_path = os.path.join(repo_root, rel_path)
    if not os.path.isfile(full_path):
        return None
    with open(full_path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read()


def run(repo_root, staged=False, rev=None):
    """Return (number of translated files, failure lines)."""
    translated = 0
    failures = []
    for rel_path in list_paths(repo_root, staged=staged, rev=rev):
        text = read_text(repo_root, rel_path, staged=staged, rev=rev)
        if text is None or first_citation(text) is None:
            continue
        translated += 1
        failure = check_text(rel_path, text)
        if failure:
            failures.append(failure)
    return translated, failures


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="check the files staged for commit")
    mode.add_argument("--rev", default="", help="check every file in this commit's tree")
    parser.add_argument(
        "--repo-root",
        default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        help="repository root (default: this file's repository)",
    )
    args = parser.parse_args(argv)
    try:
        translated, failures = run(args.repo_root, staged=args.staged, rev=args.rev or None)
    except RuntimeError as exc:
        print(f"[SHOWDOWN NOTICE ERROR] {exc}")
        return 2
    for line in failures:
        print(line)
    if failures:
        print(f"[SHOWDOWN NOTICE FAIL] {len(failures)} of {translated} translated file(s) miss the notice.")
        return 1
    print(f"[SHOWDOWN NOTICE OK] translated={translated}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
