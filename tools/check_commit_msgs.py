#!/usr/bin/env python3
"""
tools/check_commit_msgs.py — Commit-Message Format Guard (Item 170 / F160, Item 171 / F162, Item 174 / F164, F166, Item 202 / F175, F176).

Enforces standing constraint 13 and standing constraint 5 on commit messages in --file mode
(for .githooks/commit-msg) or across git commit ranges in --range mode (for CI and test_runner.py):
  - Rule 1 (Item 174 / F164): no line may hold a home-folder path (/Users/<name>/, /home/<name>/,
    C:\\Users\\<name>\\, C:/Users/<name>/, or the running machine's home directory). Applies to every
    message (ordinary, merge, revert, reapply) in both --file and --range modes; refusal never
    prints the path and advises writing a repo-relative path or 'the private proof folder'.
  - Rule 2 (Item 174 / F164, Decision 131): in --range mode, ancestors of PATH_RULE_EXEMPT_THROUGH
    (5c27fa1db1e63ad854f520250edcc3d33d43bd2e, inclusive) skip Rule 1 only so history is never
    rewritten. Nothing is exempt in --file mode or when that commit is absent.
  - Item 202 / F175, F176 (three new rules; skipped only for ancestors of NEW_RULES_EXEMPT_THROUGH
    24e49708dddbad90d0ac4ac90ce5463b4b47eafe inclusive in --range mode, never in --file mode or
    when absent):
    - ~/ path check (Item 202 / F176): no line in any message may hold ~/ followed by a letter,
      digit, '.', '_', or '-' after start-of-line or any delimiter HOME_PATH_RE allows before a
      path; refusal never prints the path.
    - Private folder name check (Item 202 / F176): no line in any message may hold
      tenth_spring_private in any letter case; refusal never prints the path or name.
    - Reading-pass line check (Item 202 / F175): ordinary messages (not git's merge, revert, or
      reapply messages) must hold a body line matching
      ^R13: signed off by \\S.*, who did not write the code: \\S.*$.
  - Ordinary messages:
    - Line 1 matches ^(feat|fix|docs|test|refactor|chore|perf|build|ci|style)\\([a-z0-9-]+\\): .+ \\((Item \\d+[a-c]?|F\\d+)\\)$
    - Line 2 is empty
    - A non-empty body follows on Line 3+ (with the R13 reading-pass line unless exempt)
  - Git's own merge messages (Item 171 / F162):
    - In --file mode while a merge is in progress (MERGE_HEAD exists in the repo root),
      line 1 matching ^Merge (branch|branches|remote-tracking branch|tag|commit) .+$ (no body required)
  - Git's own revert and reapply messages (Item 171 / F162, Item 174 / F166):
    - In both --file and --range modes, line 1 matching ^Revert "<S>"$ or ^Reapply "<T>"$ with an
      empty line 2 and a line matching ^This reverts commit ([0-9a-f]{40})\\.$ on line 3+ (using the
      first such line's hash <H>), only when <H> names a commit in the repository and line 1 matches
      the exact subject git writes from <H>'s first non-blank line.

Skips merge commits in --range mode and any commit that is an ancestor of EXEMPT_ANCESTOR
(6c70a60e640e3f012789a5e510b8f94cd0a13736) so public history is never rewritten.
"""

import argparse
import os
import re
import subprocess
import sys

EXEMPT_ANCESTOR = "6c70a60e640e3f012789a5e510b8f94cd0a13736"
PATH_RULE_EXEMPT_THROUGH = "5c27fa1db1e63ad854f520250edcc3d33d43bd2e"
NEW_RULES_EXEMPT_THROUGH = "24e49708dddbad90d0ac4ac90ce5463b4b47eafe"

SUBJECT_RE = re.compile(
    r"^(feat|fix|docs|test|refactor|chore|perf|build|ci|style)\([a-z0-9-]+\): .+ \((Item \d+[a-c]?|F\d+)\)$"
)
MERGE_SUBJECT_RE = re.compile(r"^Merge (branch|branches|remote-tracking branch|tag|commit) .+$")
REVERT_SUBJECT_RE = re.compile(r'^Revert "(.+)"$')
REAPPLY_SUBJECT_RE = re.compile(r'^Reapply "(.+)"$')
REVERTS_LINE_RE = re.compile(r"^This reverts commit ([0-9a-f]{40})\.$")
HOME_PATH_RE = re.compile(r"""(?:^|[\s"'`(<\[{=:,;])(?:/Users|/home)/[A-Za-z0-9._-]+""")
WIN_HOME_RE = re.compile(r"(?i)\b[A-Z]:\\Users\\[^\\\s]+")
TILDE_PATH_RE = re.compile(r"""(?:^|[\s"'`(<\[{=:,;])~/[A-Za-z0-9._-]+""")
PRIVATE_FOLDER_RE = re.compile(r"tenth_spring_private", re.IGNORECASE)
R13_LINE_RE = re.compile(r"^R13: signed off by \S.*, who did not write the code: \S.*$")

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


def validate_message(
    raw_text,
    is_hook_file=False,
    merging=False,
    commit_subject=None,
    check_paths=True,
    home=None,
    check_new_rules=True,
):
    """
    Validates a commit message and returns a list of failure reason strings (empty if valid).
    """
    if is_hook_file:
        text = _clean_hook_message(raw_text)
    else:
        text = raw_text.replace("\r\n", "\n").replace("\r", "\n")

    lines = text.split("\n")
    errors = []

    if check_paths or check_new_rules:
        effective_home = os.path.expanduser("~") if home is None else home
        check_home = check_paths and bool(effective_home) and len(effective_home) > 1
        for idx, ln in enumerate(lines, 1):
            if check_paths and (
                HOME_PATH_RE.search(ln)
                or WIN_HOME_RE.search(ln)
                or (check_home and effective_home in ln)
            ):
                errors.append(
                    f"line {idx} holds a home-folder path; write a repo-relative path, or 'the private proof folder'"
                )
            if check_new_rules:
                if TILDE_PATH_RE.search(ln):
                    errors.append(
                        f"line {idx} holds a ~/ path; write a repo-relative path, or 'the private proof folder'"
                    )
                if PRIVATE_FOLDER_RE.search(ln):
                    errors.append(
                        f"line {idx} names a private folder; write 'the private proof folder'"
                    )

    if not lines or not lines[0].strip():
        errors.append("line 1 is empty")
        return errors

    subject = lines[0]

    if merging and MERGE_SUBJECT_RE.match(subject):
        return errors

    revert_match = REVERT_SUBJECT_RE.match(subject)
    reapply_match = REAPPLY_SUBJECT_RE.match(subject) if not revert_match else None
    if (revert_match or reapply_match) and len(lines) >= 3 and lines[1] == "":
        rev_hash = None
        for ln in lines[2:]:
            m = REVERTS_LINE_RE.match(ln)
            if m:
                rev_hash = m.group(1)
                break
        if rev_hash is not None:
            target_subject = commit_subject(rev_hash) if commit_subject is not None else None
            if target_subject is None:
                errors.append("the revert names a commit that isn't in this repository")
            elif revert_match:
                if subject == f'Revert "{target_subject}"':
                    return errors
                errors.append("the revert's subject isn't the one git writes for that commit")
            else:
                if (
                    target_subject.startswith('Revert "')
                    and target_subject.endswith('"')
                    and len(target_subject) > len('Revert ""')
                    and not target_subject[len('Revert "'):].startswith('Revert "')
                    and subject == 'Reapply "' + target_subject[len('Revert "'):]
                ):
                    return errors
                errors.append("the revert's subject isn't the one git writes for that commit")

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

    if check_new_rules and not any(R13_LINE_RE.match(ln) for ln in body_lines):
        errors.append(
            "the body has no line 'R13: signed off by <verifier>, who did not write the code: <what they ran and read>'"
        )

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


def _get_commit_subject(repo_root, rev):
    """Returns the first non-blank line of commit `rev`'s message, or None if not in `repo_root`."""
    if not _commit_exists(repo_root, rev):
        return None
    res = subprocess.run(
        ["git", "show", "-s", "--format=%B", rev],
        cwd=repo_root,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        return None
    text = res.stdout.replace("\r\n", "\n").replace("\r", "\n")
    for ln in text.split("\n"):
        if ln.strip():
            return ln
    return ""


def _make_subject_lookup(repo_root):
    cache = {}

    def lookup(rev):
        if rev not in cache:
            cache[rev] = _get_commit_subject(repo_root, rev)
        return cache[rev]

    return lookup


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
    lookup = _make_subject_lookup(effective_root)
    errors = validate_message(
        raw_text,
        is_hook_file=True,
        merging=merging,
        commit_subject=lookup,
        check_paths=True,
        check_new_rules=True,
    )
    if errors:
        return 1, [(msg_path, errors)]
    return 1, []


def check_range(
    repo_root,
    commit_range,
    exempt_ancestor=EXEMPT_ANCESTOR,
    path_exempt_through=PATH_RULE_EXEMPT_THROUGH,
    new_rules_exempt_through=NEW_RULES_EXEMPT_THROUGH,
):
    """
    Checks all non-merge commits in `commit_range`, skipping commits that are ancestors of
    `exempt_ancestor`, exempting ancestors of `path_exempt_through` from Rule 1 only, and
    exempting ancestors of `new_rules_exempt_through` from Item 202's three new rules only.
    Returns (checked_count, failures) where failures is a list of (short_sha, [reasons]).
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
    path_exempt_present = _commit_exists(repo_root, path_exempt_through)
    new_rules_exempt_present = _commit_exists(repo_root, new_rules_exempt_through)
    lookup = _make_subject_lookup(repo_root)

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
        check_paths = not (path_exempt_present and _is_ancestor(repo_root, sha, path_exempt_through))
        check_new_rules = not (
            new_rules_exempt_present and _is_ancestor(repo_root, sha, new_rules_exempt_through)
        )
        errors = validate_message(
            msg_res.stdout,
            is_hook_file=False,
            merging=False,
            commit_subject=lookup,
            check_paths=check_paths,
            check_new_rules=check_new_rules,
        )
        if errors:
            failures.append((sha[:7], errors))

    return checked, failures


def main():
    script_repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser(
        description="Check commit message format (Item 170 / F160, Item 171 / F162, Item 174 / F164, F166, Item 202 / F175, F176)."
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
    parser.add_argument(
        "--path-exempt-through",
        default=PATH_RULE_EXEMPT_THROUGH,
        help="Skip Rule 1 (home-folder path check) for ancestors of this SHA (empty string disables exemption).",
    )
    parser.add_argument(
        "--new-rules-exempt-through",
        default=NEW_RULES_EXEMPT_THROUGH,
        help="Skip Item 202's three new rules for ancestors of this SHA (empty string disables exemption).",
    )
    args = parser.parse_args()

    try:
        if args.msg_file is not None:
            repo_root = args.repo_root if args.repo_root is not None else os.getcwd()
            checked, failures = check_file(args.msg_file, repo_root=repo_root)
        else:
            repo_root = args.repo_root if args.repo_root is not None else script_repo_root
            checked, failures = check_range(
                repo_root,
                args.commit_range,
                exempt_ancestor=args.exempt_ancestor,
                path_exempt_through=args.path_exempt_through,
                new_rules_exempt_through=args.new_rules_exempt_through,
            )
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
