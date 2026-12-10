#!/usr/bin/env python3
"""
tools/check_commit_msgs.py — Commit-Message Format Guard (Item 170 / F160, Item 171 / F162).

Enforces standing constraint 13 on commit messages in --file mode (for .githooks/commit-msg)
or across git commit ranges in --range mode (for CI and test_runner.py):
  - Line 1 matches ^(feat|fix|docs|test|refactor|chore|perf|build|ci|style)\\([a-z0-9-]+\\): .+ \\((Item \\d+[a-c]?|F\\d+)\\)$
  - Line 2 is empty
  - A non-empty body follows on Line 3+

Also accepts git's own merge and revert messages (Item 171 / F162):
  - In --file mode while a merge is in progress (MERGE_HEAD exists in the repo root),
    line 1 matching ^Merge (branch|branches|remote-tracking branch|tag|commit) .+$ (no body required)
  - In both --file and --range modes, line 1 matching ^Revert ".+"$ with an empty line 2
    and a line matching ^This reverts commit [0-9a-f]{40}\\.$ on line 3+

Skips merge commits in --range mode and any commit that is an ancestor of EXEMPT_ANCESTOR
(6c70a60e640e3f012789a5e510b8f94cd0a13736) so public history is never rewritten.
"""

import argparse
import os
import re
import subprocess
import sys

EXEMPT_ANCESTOR = "6c70a60e640e3f012789a5e510b8f94cd0a13736"

SUBJECT_RE = re.compile(
    r"^(feat|fix|docs|test|refactor|chore|perf|build|ci|style)\([a-z0-9-]+\): .+ \((Item \d+[a-c]?|F\d+)\)$"
)
MERGE_SUBJECT_RE = re.compile(r"^Merge (branch|branches|remote-tracking branch|tag|commit) .+$")
REVERT_SUBJECT_RE = re.compile(r'^Revert ".+"$')
REVERTS_LINE_RE = re.compile(r"^This reverts commit [0-9a-f]{40}\.$")

SCISSORS_PREFIX = "# ------------------------ >8 ------------------------"


def _clean_hook_message(raw_text):
    """Strips git scissors diff sections and #-prefixed comment lines from a COMMIT_EDITMSG file."""
    text = raw_text.replace("\r\n", "\n").replace("\r", "\n")
    kept = []
    for line in text.split("\n"):
        if line.startswith(SCISSORS_PREFIX):
            break
        if line.startswith("#"):
            continue
        kept.append(line)
    return "\n".join(kept)


def validate_message(raw_text, is_hook_file=False, merging=False):
    """
    Validates a commit message and returns a list of failure reason strings (empty if valid).
    """
    if is_hook_file:
        text = _clean_hook_message(raw_text)
    else:
        text = raw_text.replace("\r\n", "\n").replace("\r", "\n")

    lines = text.split("\n")
    errors = []

    if not lines or not lines[0].strip():
        errors.append("line 1 is empty")
        return errors

    subject = lines[0]

    if merging and MERGE_SUBJECT_RE.match(subject):
        return errors

    if REVERT_SUBJECT_RE.match(subject):
        if len(lines) >= 3 and lines[1] == "" and any(REVERTS_LINE_RE.match(ln) for ln in lines[2:]):
            return errors

    if not SUBJECT_RE.match(subject):
        errors.append(
            "line 1 must match 'type(scope): summary (Item N|F<n>)'"
        )

    if len(lines) < 2:
        errors.append("line 2 must be empty and followed by a commit body")
        return errors

    if lines[1] != "":
        errors.append("line 2 must be empty (blank line required between subject and body)")

    body_lines = lines[2:]
    if not any(ln.strip() for ln in body_lines):
        errors.append("commit body on line 3+ must be non-empty")

    return errors


def _commit_exists(repo_root, rev):
    if not rev:
        return False
    res = subprocess.run(
        ["git", "cat-file", "-e", f"{rev}^{{commit}}"],
        cwd=repo_root,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return res.returncode == 0


def _is_ancestor(repo_root, maybe_ancestor, descendant):
    res = subprocess.run(
        ["git", "merge-base", "--is-ancestor", maybe_ancestor, descendant],
        cwd=repo_root,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return res.returncode == 0


def _is_merge_in_progress(repo_dir):
    """Returns True if a git merge is currently in progress in `repo_dir`."""
    res = subprocess.run(
        ["git", "rev-parse", "-q", "--verify", "MERGE_HEAD"],
        cwd=repo_dir,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return res.returncode == 0


def check_file(msg_path, repo_root=None):
    """Checks a single commit message file. Returns (checked_count, failures)."""
    with open(msg_path, "r", encoding="utf-8", errors="replace") as fh:
        raw_text = fh.read()
    effective_root = repo_root if repo_root is not None else os.getcwd()
    merging = _is_merge_in_progress(effective_root)
    errors = validate_message(raw_text, is_hook_file=True, merging=merging)
    if errors:
        return 1, [(msg_path, errors)]
    return 1, []


def check_range(repo_root, commit_range, exempt_ancestor=EXEMPT_ANCESTOR):
    """
    Checks all non-merge commits in `commit_range`, skipping commits that are ancestors of
    `exempt_ancestor`. Returns (checked_count, failures) where failures is a list of
    (short_sha, [reasons]).
    """
    if ".." in commit_range:
        left, right = commit_range.split("..", 1)
        if not left or set(left) == {"0"}:
            rev_args = [right]
        else:
            rev_args = [commit_range]
    else:
        rev_args = [commit_range]

    res = subprocess.run(
        ["git", "rev-list", "--no-merges", *rev_args],
        cwd=repo_root,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        raise RuntimeError(f"git rev-list failed for '{commit_range}': {res.stderr.strip()}")

    commits = [c.strip() for c in res.stdout.splitlines() if c.strip()]
    exempt_present = _commit_exists(repo_root, exempt_ancestor)

    checked = 0
    failures = []
    for sha in commits:
        if exempt_present and _is_ancestor(repo_root, sha, exempt_ancestor):
            continue
        msg_res = subprocess.run(
            ["git", "show", "-s", "--format=%B", sha],
            cwd=repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
        )
        if msg_res.returncode != 0:
            raise RuntimeError(f"git show failed for {sha}: {msg_res.stderr.strip()}")
        checked += 1
        errors = validate_message(msg_res.stdout, is_hook_file=False)
        if errors:
            failures.append((sha[:7], errors))

    return checked, failures


def main():
    script_repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser(
        description="Check commit message format (Item 170 / F160, Item 171 / F162)."
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--file", dest="msg_file", default=None, help="Path to a commit message file.")
    group.add_argument("--range", dest="commit_range", default=None, help="Git revision range (e.g. origin/main..HEAD or HEAD).")
    parser.add_argument(
        "--repo-root",
        default=None,
        help="Repository root directory (defaults to cwd in --file mode, or this script's parent repo in --range mode).",
    )
    parser.add_argument(
        "--exempt-ancestor",
        default=EXEMPT_ANCESTOR,
        help="Skip commits that are ancestors of this SHA (empty string disables exemption).",
    )
    args = parser.parse_args()

    try:
        if args.msg_file is not None:
            repo_root = args.repo_root if args.repo_root is not None else os.getcwd()
            checked, failures = check_file(args.msg_file, repo_root=repo_root)
        else:
            repo_root = args.repo_root if args.repo_root is not None else script_repo_root
            checked, failures = check_range(repo_root, args.commit_range, exempt_ancestor=args.exempt_ancestor)
    except Exception as exc:
        print(f"[COMMIT MSG ERROR] {exc}", file=sys.stderr)
        sys.exit(1)

    if failures:
        for label, reasons in failures:
            print(f"[COMMIT MSG FAIL] {label}: {'; '.join(reasons)}")
        sys.exit(1)

    print(f"[COMMIT MSG OK] checked {checked}")
    sys.exit(0)


if __name__ == "__main__":
    main()
