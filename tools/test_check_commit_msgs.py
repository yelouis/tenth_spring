#!/usr/bin/env python3
"""
tools/test_check_commit_msgs.py — Unit tests for tools/check_commit_msgs.py (Item 170 / F160, Item 171 / F162, Item 174 / F164, F166, Item 202 / F175, F176).
Uses strictly synthetic messages and throwaway git repositories.
"""

import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.abspath(os.path.join(os.path.dirname(__file__), "check_commit_msgs.py"))


def _load_checker_module():
    spec = importlib.util.spec_from_file_location("check_commit_msgs", SCRIPT)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


CHECKER = _load_checker_module()


class TestCheckCommitMsgs(unittest.TestCase):
    VALID_R13 = (
        "R13: signed off by verifier-1, who did not write the code: "
        "ran unit tests and verified diff."
    )

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="commit_msg_test_")
        self.repo = os.path.join(self.tmp, "repo")
        os.makedirs(self.repo)
        self._git(["init", "-q"])
        self._git(["config", "user.email", "test@example.com"])
        self._git(["config", "user.name", "Test Runner"])
        self._counter = 0

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _git(self, args):
        return subprocess.run(
            ["git"] + args,
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=True,
        )

    def _commit(self, message):
        self._counter += 1
        fname = f"file_{self._counter}.txt"
        with open(os.path.join(self.repo, fname), "w", encoding="utf-8") as fh:
            fh.write(f"payload {self._counter}\n")
        self._git(["add", fname])
        msg_path = os.path.join(self.tmp, f"msg_{self._counter}.txt")
        with open(msg_path, "w", encoding="utf-8") as fh:
            fh.write(message)
        self._git(["commit", "--cleanup=verbatim", "-F", msg_path])
        return self._git(["rev-parse", "HEAD"]).stdout.strip()

    def _run_checker(self, extra_args):
        cmd = [sys.executable, "-I", SCRIPT] + extra_args
        return subprocess.run(
            cmd,
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )

    def test_good_message_passes_file_and_range(self):
        good_item = (
            "fix(guard): catch lowercase names in code and paths (Item 170)\n"
            "\n"
            "Why: prevent hidden names from landing in the public repository.\n"
            f"{self.VALID_R13}\n"
        )
        good_finding = (
            "fix(battle): stop secondary inheritance bug (F156)\n"
            "\n"
            "Why: move effects must not leak into ability callbacks.\n"
            f"{self.VALID_R13}\n"
        )
        good_split = (
            "feat(quests): run neighbourhood quests as designed (Item 165a)\n"
            "\n"
            "Why: first half of the neighbourhood quest flow.\n"
            f"{self.VALID_R13}\n"
        )
        for idx, msg in enumerate((good_item, good_finding, good_split), 1):
            p = os.path.join(self.tmp, f"good_{idx}.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
            self.assertIn("[COMMIT MSG OK] checked 1", res.stdout)

        sha1 = self._commit(good_item)
        self._commit(good_finding)
        sha3 = self._commit(good_split)
        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", f"{sha1}^..{sha3}", "--exempt-ancestor", ""]
        )
        # First commit has no parent; use HEAD directly to check all 3
        res_all = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_all.returncode, 0, res_all.stdout + res_all.stderr)
        self.assertIn("[COMMIT MSG OK] checked 3", res_all.stdout)
        self.assertNotEqual(res_range.returncode, 0)

    def test_no_blank_second_line_fails_like_77ad337(self):
        # Exact structural shape of 77ad337: subject on line 1, body starts immediately on line 2.
        no_blank = (
            "feat(explore): clear obstacles and verify puzzle layout (Item 164)\n"
            "Independent Verification: checked 96 rules and numbers; all pass.\n"
        )
        p = os.path.join(self.tmp, "no_blank.txt")
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(no_blank)
        res_file = self._run_checker(["--file", p])
        self.assertEqual(res_file.returncode, 1, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG FAIL]", res_file.stdout)
        self.assertIn("line 2 must be empty", res_file.stdout)

        bad_sha = self._commit(no_blank)
        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 1, res_range.stdout + res_range.stderr)
        self.assertIn(bad_sha[:7], res_range.stdout)
        self.assertIn("line 2 must be empty", res_range.stdout)

    def test_missing_item_or_finding_tag_fails(self):
        missing_tag = (
            "fix(guard): catch lowercase names in code and paths\n"
            "\n"
            "Why: forgot the trailing Item or Finding number.\n"
        )
        p = os.path.join(self.tmp, "missing_tag.txt")
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(missing_tag)
        res_file = self._run_checker(["--file", p])
        self.assertEqual(res_file.returncode, 1, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG FAIL]", res_file.stdout)
        self.assertIn("line 1 must match", res_file.stdout)

        bad_sha = self._commit(missing_tag)
        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 1, res_range.stdout + res_range.stderr)
        self.assertIn(bad_sha[:7], res_range.stdout)

    def test_missing_body_or_comment_only_body_fails(self):
        no_body = "fix(guard): catch lowercase names (Item 170)\n\n"
        comment_only = (
            "fix(guard): catch lowercase names (Item 170)\n"
            "\n"
            "# Please enter the commit message for your changes.\n"
        )
        for idx, msg in enumerate((no_body, comment_only), 1):
            p = os.path.join(self.tmp, f"nobody_{idx}.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("body", res.stdout)

    def test_exempt_ancestor_and_merge_commits_are_skipped(self):
        # Legacy commit with 77ad337 shape (no blank line 2) and missing tag
        legacy_sha = self._commit(
            "feat(explore): legacy commit with no blank line (Item 164)\n"
            "Body started on line 2 without a blank separator.\n"
        )
        exempt_tip = self._commit(
            "feat(quests): cutoff ancestor commit (Item 166)\n"
            "\n"
            "Why: marks the end of legacy history.\n"
        )
        # New commit after exempt ancestor must be checked and pass
        new_sha = self._commit(
            "fix(guard): enforce commit format (Item 170)\n"
            "\n"
            "Why: enforce standing constraint 13 automatically.\n"
            f"{self.VALID_R13}\n"
        )
        res_ok = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", exempt_tip]
        )
        self.assertEqual(res_ok.returncode, 0, res_ok.stdout + res_ok.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_ok.stdout)

        # Without exemption, legacy_sha is caught and reported by short hash
        res_no_exempt = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_no_exempt.returncode, 1, res_no_exempt.stdout + res_no_exempt.stderr)
        self.assertIn(legacy_sha[:7], res_no_exempt.stdout)
        self.assertNotIn(new_sha[:7], res_no_exempt.stdout)

        # Merge commit with non-conventional subject is skipped
        cur_branch = self._git(["rev-parse", "--abbrev-ref", "HEAD"]).stdout.strip()
        self._git(["checkout", "-q", "-b", "side"])
        self._commit(
            "test(guard): side branch commit (Item 170)\n"
            "\n"
            "Why: verify merge commits are skipped.\n"
            f"{self.VALID_R13}\n"
        )
        self._git(["checkout", "-q", cur_branch])
        self._commit(
            "chore(guard): main branch commit (Item 170)\n"
            "\n"
            "Why: create divergence for merge test.\n"
            f"{self.VALID_R13}\n"
        )
        self._git(["merge", "--no-ff", "-q", "side", "-m", "Merge branch 'side'"])
        res_merge = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", exempt_tip]
        )
        self.assertEqual(res_merge.returncode, 0, res_merge.stdout + res_merge.stderr)
        self.assertIn("[COMMIT MSG OK] checked 3", res_merge.stdout)

    def _install_commit_msg_hook(self):
        hooks_dir = os.path.join(self.repo, ".githooks")
        os.makedirs(hooks_dir, exist_ok=True)
        hook_path = os.path.join(hooks_dir, "commit-msg")
        with open(hook_path, "w", encoding="utf-8") as fh:
            fh.write(
                "#!/bin/sh\n"
                "set -e\n"
                f'"{sys.executable}" -I "{SCRIPT}" --file "$1"\n'
            )
        os.chmod(hook_path, 0o755)
        self._git(["config", "core.hooksPath", ".githooks"])

    def _commit_with_hook_check(self, message_args):
        self._counter += 1
        fname = f"file_{self._counter}.txt"
        with open(os.path.join(self.repo, fname), "w", encoding="utf-8") as fh:
            fh.write(f"payload {self._counter}\n")
        self._git(["add", fname])
        return subprocess.run(
            ["git", "commit"] + message_args,
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )

    def test_merge_message_passes_during_real_merge(self):
        self._install_commit_msg_hook()
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")
        main_branch = self._git(["rev-parse", "--abbrev-ref", "HEAD"]).stdout.strip()

        self._git(["checkout", "-q", "-b", "item-x"])
        self._commit(f"feat(core): side commit (Item 2)\n\nWhy: branch work.\n{self.VALID_R13}\n")

        self._git(["checkout", "-q", main_branch])
        self._commit(f"feat(core): main commit (Item 3)\n\nWhy: diverge main.\n{self.VALID_R13}\n")

        merge_res = subprocess.run(
            ["git", "merge", "--no-ff", "--no-commit", "item-x"],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(merge_res.returncode, 0, merge_res.stdout + merge_res.stderr)

        merge_msg_path = os.path.join(self.repo, ".git", "MERGE_MSG")
        self.assertTrue(os.path.exists(merge_msg_path))
        with open(merge_msg_path, "r", encoding="utf-8") as fh:
            self.assertEqual(fh.read().splitlines()[0], "Merge branch 'item-x'")

        res_file = self._run_checker(["--file", merge_msg_path])
        self.assertEqual(res_file.returncode, 0, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_file.stdout)

        # Non-merge subject without valid format must still fail during a merge.
        bad_p = os.path.join(self.tmp, "bad_during_merge.txt")
        with open(bad_p, "w", encoding="utf-8") as fh:
            fh.write("not a valid merge or conventional message\n")
        res_bad = self._run_checker(["--file", bad_p])
        self.assertEqual(res_bad.returncode, 1, res_bad.stdout + res_bad.stderr)

        # Finishing the merge commit with the hook enabled must also succeed.
        finish_res = subprocess.run(
            ["git", "commit", "--no-edit"],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(finish_res.returncode, 0, finish_res.stdout + finish_res.stderr)

        # Direct non-ff merge (without --no-commit) also triggers commit-msg hook and passes.
        self._git(["checkout", "-q", "-b", "item-y"])
        self._commit(f"feat(core): second branch commit (Item 4)\n\nWhy: second merge.\n{self.VALID_R13}\n")
        self._git(["checkout", "-q", main_branch])
        self._commit(f"feat(core): advance main (Item 5)\n\nWhy: force non-ff.\n{self.VALID_R13}\n")
        auto_merge = subprocess.run(
            ["git", "merge", "--no-ff", "item-y"],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(auto_merge.returncode, 0, auto_merge.stdout + auto_merge.stderr)

    def test_merge_message_fails_without_merge_in_progress(self):
        self._install_commit_msg_hook()
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")

        msg_path = os.path.join(self.tmp, "fake_merge.txt")
        with open(msg_path, "w", encoding="utf-8") as fh:
            fh.write("Merge branch 'item-x'\n")
        res_file = self._run_checker(["--file", msg_path])
        self.assertEqual(res_file.returncode, 1, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG FAIL]", res_file.stdout)
        self.assertIn("line 1 must match", res_file.stdout)

        # Hand-written merge subject outside a merge must be refused by the hook.
        hook_res = self._commit_with_hook_check(["-m", "Merge branch 'item-x'"])
        self.assertNotEqual(hook_res.returncode, 0, hook_res.stdout + hook_res.stderr)

        # A non-merge commit with a merge subject (bypassing hook) fails --range too.
        fake_sha = self._commit_no_verify("Merge branch 'item-x'\n\nWhy: fake merge body.\n")
        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 1, res_range.stdout + res_range.stderr)
        self.assertIn(fake_sha[:7], res_range.stdout)

    def test_real_git_revert_passes_file_hook_and_range(self):
        self._install_commit_msg_hook()
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")
        target_sha = self._commit(
            f"feat(core): add feature (Item 2)\n\nWhy: feature to revert.\n{self.VALID_R13}\n"
        )

        rev_res = subprocess.run(
            ["git", "revert", "--no-edit", target_sha],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(rev_res.returncode, 0, rev_res.stdout + rev_res.stderr)

        revert_msg = self._git(["show", "-s", "--format=%B", "HEAD"]).stdout
        self.assertIn(f"This reverts commit {target_sha}.", revert_msg)

        msg_path = os.path.join(self.tmp, "revert_msg.txt")
        with open(msg_path, "w", encoding="utf-8") as fh:
            fh.write(revert_msg)
        res_file = self._run_checker(["--file", msg_path])
        self.assertEqual(res_file.returncode, 0, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_file.stdout)

        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 0, res_range.stdout + res_range.stderr)
        self.assertIn("[COMMIT MSG OK] checked 3", res_range.stdout)

        # Also exercise the live commit-msg hook via git revert --no-commit + git commit --no-edit.
        target2_sha = self._commit(
            f"feat(core): add second feature (Item 3)\n\nWhy: revert via hook.\n{self.VALID_R13}\n"
        )
        self._git(["revert", "--no-commit", target2_sha])
        hook_commit = subprocess.run(
            ["git", "commit", "--no-edit"],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(hook_commit.returncode, 0, hook_commit.stdout + hook_commit.stderr)

    def test_revert_subject_without_reverts_line_fails(self):
        self._install_commit_msg_hook()
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")

        bad_cases = [
            'Revert "feat(core): add feature (Item 2)"\n\nManual revert without commit hash.\n',
            'Revert "feat(core): add feature (Item 2)"\n\nThis reverts commit 1234567.\n',
            f'Revert "feat(core): add feature (Item 2)"\nThis reverts commit {"a" * 40}.\n',
        ]
        for idx, msg in enumerate(bad_cases, 1):
            p = os.path.join(self.tmp, f"bad_revert_{idx}.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[COMMIT MSG FAIL]", res.stdout)

        hook_res = self._commit_with_hook_check(
            ["-m", 'Revert "feat(core): add feature (Item 2)"', "-m", "Why: no reverts line."]
        )
        self.assertNotEqual(hook_res.returncode, 0, hook_res.stdout + hook_res.stderr)

        bad_sha = self._commit_no_verify(
            'Revert "feat(core): add feature (Item 2)"\n\nManual revert without commit hash.\n'
        )
        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 1, res_range.stdout + res_range.stderr)
        self.assertIn(bad_sha[:7], res_range.stdout)

    def _commit_no_verify(self, message):
        self._counter += 1
        fname = f"file_{self._counter}.txt"
        with open(os.path.join(self.repo, fname), "w", encoding="utf-8") as fh:
            fh.write(f"payload {self._counter}\n")
        self._git(["add", fname])
        msg_path = os.path.join(self.tmp, f"msg_{self._counter}.txt")
        with open(msg_path, "w", encoding="utf-8") as fh:
            fh.write(message)
        self._git(["commit", "--no-verify", "--cleanup=verbatim", "-F", msg_path])
        return self._git(["rev-parse", "HEAD"]).stdout.strip()

    def test_home_folder_paths_refused_without_printing_path(self):
        refused_lines = [
            "- Spec: /Users/example/project/docs/x.md §4a",
            "(/home/someone/notes.txt)",
            'see "C:\\Users\\someone\\x"',
            "C:/Users/someone/x",
            "cd x=/Users/example",
        ]
        for body_line in refused_lines:
            msg = f"feat(guard): sample commit (Item 174)\n\n{body_line}\n{self.VALID_R13}\n"
            errors = CHECKER.validate_message(msg, home="/Users/example")
            self.assertTrue(errors, f"expected refusal for: {body_line!r}")
            joined = "; ".join(errors)
            self.assertIn(
                "line 3 holds a home-folder path; write a repo-relative path, or 'the private proof folder'",
                joined,
            )
            self.assertNotIn("example", joined)
            self.assertNotIn("someone", joined)

        # Also refused via the running machine's home parameter even without /Users or /home prefix
        custom_home = "/opt/acct_secret"
        msg_home = f"feat(guard): sample commit (Item 174)\n\nRef {custom_home}/notes\n{self.VALID_R13}\n"
        errors_home = CHECKER.validate_message(msg_home, home=custom_home)
        self.assertTrue(errors_home)
        self.assertNotIn("acct_secret", "; ".join(errors_home))

        # Rule 1 also runs before merge and revert early returns
        merge_bad = "Merge branch 'item-x'\n\nNote /Users/example/a\n"
        merge_errs = CHECKER.validate_message(merge_bad, merging=True, home="/Users/example")
        self.assertTrue(merge_errs)
        self.assertNotIn("example", "; ".join(merge_errs))

        fake_sha = "b" * 40
        revert_bad = (
            'Revert "feat(core): add feature (Item 2)"\n\n'
            f"This reverts commit {fake_sha}.\n"
            "- Spec: /Users/example/docs/x.md\n"
        )
        revert_errs = CHECKER.validate_message(
            revert_bad,
            commit_subject=lambda h: "feat(core): add feature (Item 2)" if h == fake_sha else None,
            home="/Users/example",
        )
        self.assertTrue(revert_errs)
        self.assertNotIn("example", "; ".join(revert_errs))

    def test_allowed_paths_and_tokens_pass(self):
        allowed_lines = [
            "game/home/pc_box_service.gd",
            "tools/home/x.py",
            "https://example.com/home/page",
            "the private proof folder",
            "the /Users/ and /home/ folders",
            "/Users/<name>/",
        ]
        for body_line in allowed_lines:
            msg = f"feat(guard): sample commit (Item 174)\n\n{body_line}\n{self.VALID_R13}\n"
            errors = CHECKER.validate_message(msg, home="/Users/example")
            self.assertEqual(errors, [], f"unexpected refusal for {body_line!r}: {errors}")

    def test_range_path_rule_and_exemption(self):
        self._commit(f"feat(core): clean base (Item 1)\n\nWhy: clean commit.\n{self.VALID_R13}\n")
        bad_sha = self._commit(
            f"feat(audio): legacy path commit (Item 173)\n\n- Spec: /Users/example/x\n{self.VALID_R13}\n"
        )
        self._commit(f"feat(guard): later clean commit (Item 174)\n\nWhy: clean follow-up.\n{self.VALID_R13}\n")

        # Without exemption (5c27fa1 not in temp repo), --range HEAD fails and does not leak path
        checked, failures = CHECKER.check_range(self.repo, "HEAD", exempt_ancestor="")
        self.assertEqual(checked, 3)
        self.assertEqual(len(failures), 1)
        self.assertEqual(failures[0][0], bad_sha[:7])
        joined = "; ".join(failures[0][1])
        self.assertIn("line 3 holds a home-folder path", joined)
        self.assertNotIn("example", joined)

        res_cli_fail = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_cli_fail.returncode, 1, res_cli_fail.stdout + res_cli_fail.stderr)
        self.assertIn(bad_sha[:7], res_cli_fail.stdout)
        self.assertNotIn("example", res_cli_fail.stdout)

        # Passing bad_sha as path_exempt_through exempts Rule 1 for bad_sha and its ancestors
        checked_ok, failures_ok = CHECKER.check_range(
            self.repo, "HEAD", exempt_ancestor="", path_exempt_through=bad_sha
        )
        self.assertEqual(checked_ok, 3)
        self.assertEqual(failures_ok, [])

        # A newer commit after path_exempt_through with a home path is still refused
        newer_bad = self._commit(
            f"feat(guard): newer path commit (Item 175)\n\nSee (/home/someone/a)\n{self.VALID_R13}\n"
        )
        _, failures_after = CHECKER.check_range(
            self.repo, "HEAD", exempt_ancestor="", path_exempt_through=bad_sha
        )
        self.assertEqual(len(failures_after), 1)
        self.assertEqual(failures_after[0][0], newer_bad[:7])
        self.assertNotIn("someone", "; ".join(failures_after[0][1]))

    def test_reverts_and_reapplies_verified_against_repo(self):
        self._install_commit_msg_hook()
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")
        orig_subj = "feat(core): add feature (Item 2)"
        orig_sha = self._commit(
            f"{orig_subj}\n\nWhy: feature to revert and reapply.\n{self.VALID_R13}\n"
        )

        # 1. Real git revert passes hook, --file, and --range
        rev_res = subprocess.run(
            ["git", "revert", "--no-edit", orig_sha],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(rev_res.returncode, 0, rev_res.stdout + rev_res.stderr)
        revert_sha = self._git(["rev-parse", "HEAD"]).stdout.strip()

        # 2. Real git revert of the revert (Reapply "...") passes hook, --file, and --range
        reapply_res = subprocess.run(
            ["git", "revert", "--no-edit", revert_sha],
            cwd=self.repo,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        self.assertEqual(reapply_res.returncode, 0, reapply_res.stdout + reapply_res.stderr)
        reapply_msg = self._git(["show", "-s", "--format=%B", "HEAD"]).stdout
        self.assertTrue(
            reapply_msg.splitlines()[0] == f'Reapply "{orig_subj}"',
            f"unexpected reapply subject: {reapply_msg!r}",
        )

        res_range_ok = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range_ok.returncode, 0, res_range_ok.stdout + res_range_ok.stderr)
        self.assertIn("[COMMIT MSG OK] checked 4", res_range_ok.stdout)

        # 3a. Twin: Revert "<real subject>" naming a made-up 40-hex hash fails hook and --file
        fake_hash = "f" * 40
        hook_missing = self._commit_with_hook_check(
            ["-m", f'Revert "{orig_subj}"', "-m", f"This reverts commit {fake_hash}."]
        )
        self.assertNotEqual(hook_missing.returncode, 0, hook_missing.stdout + hook_missing.stderr)
        self.assertIn("the revert names a commit that isn't in this repository", hook_missing.stdout + hook_missing.stderr)

        # 3b. Twin: Revert "<wrong subject>" naming real orig_sha fails hook and --file
        hook_wrong = self._commit_with_hook_check(
            ["-m", 'Revert "feat(core): wrong subject (Item 999)"', "-m", f"This reverts commit {orig_sha}."]
        )
        self.assertNotEqual(hook_wrong.returncode, 0, hook_wrong.stdout + hook_wrong.stderr)
        self.assertIn("the revert's subject isn't the one git writes for that commit", hook_wrong.stdout + hook_wrong.stderr)

        # 3c. Twin: Reapply "<T>" naming a commit whose line 1 isn't Revert "<T>" fails hook
        hook_bad_reapply = self._commit_with_hook_check(
            ["-m", f'Reapply "{orig_subj}"', "-m", f"This reverts commit {orig_sha}."]
        )
        self.assertNotEqual(hook_bad_reapply.returncode, 0, hook_bad_reapply.stdout + hook_bad_reapply.stderr)
        self.assertIn("the revert's subject isn't the one git writes for that commit", hook_bad_reapply.stdout + hook_bad_reapply.stderr)

        # 3d. validate_message with commit_subject=None never accepts a revert or reapply
        no_lookup_rev = CHECKER.validate_message(
            f'Revert "{orig_subj}"\n\nThis reverts commit {orig_sha}.\n',
            commit_subject=None,
            home="/Users/example",
        )
        self.assertTrue(no_lookup_rev)
        no_lookup_reapply = CHECKER.validate_message(
            f'Reapply "{orig_subj}"\n\nThis reverts commit {revert_sha}.\n',
            commit_subject=None,
            home="/Users/example",
        )
        self.assertTrue(no_lookup_reapply)

    def test_missing_r13_line_fails_in_file_mode(self):
        msg = (
            "feat(guard): sample feature without reading pass (Item 202)\n"
            "\n"
            "Why: demonstrate that ordinary messages require an R13 sign-off line.\n"
        )
        p = os.path.join(self.tmp, "missing_r13.txt")
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(msg)
        res = self._run_checker(["--file", p])
        self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
        self.assertIn("[COMMIT MSG FAIL]", res.stdout)
        self.assertIn(
            "the body has no line 'R13: signed off by <verifier>, who did not write the code: <what they ran and read>'",
            res.stdout,
        )

    def test_r13_line_valid_and_empty_parts_rejected(self):
        base = (
            "feat(guard): sample feature with reading pass (Item 202)\n"
            "\n"
            "Why: check valid and invalid R13 sign-off lines.\n"
        )
        good = (
            base
            + "R13: signed off by verifier-2, who did not write the code: ran the new cases red and green\n"
        )
        p_good = os.path.join(self.tmp, "good_r13.txt")
        with open(p_good, "w", encoding="utf-8") as fh:
            fh.write(good)
        res_good = self._run_checker(["--file", p_good])
        self.assertEqual(res_good.returncode, 0, res_good.stdout + res_good.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_good.stdout)

        bad_r13_lines = [
            "R13: signed off by , who did not write the code: ran the new cases red and green",
            "R13: signed off by   , who did not write the code: ran the new cases red and green",
            "R13: signed off by verifier-2, who did not write the code:",
            "R13: signed off by verifier-2, who did not write the code:   ",
            "R13: signed off by verifier-2,",
            "  R13: signed off by verifier-2, who did not write the code: leading indent",
        ]
        for idx, r13_line in enumerate(bad_r13_lines, 1):
            p_bad = os.path.join(self.tmp, f"bad_r13_{idx}.txt")
            with open(p_bad, "w", encoding="utf-8") as fh:
                fh.write(base + r13_line + "\n")
            res_bad = self._run_checker(["--file", p_bad])
            self.assertEqual(
                res_bad.returncode,
                1,
                f"expected failure for {r13_line!r}: {res_bad.stdout + res_bad.stderr}",
            )
            self.assertIn("the body has no line 'R13:", res_bad.stdout)

    def test_tilde_paths_refused_and_command_tokens_pass(self):
        refused_lines = [
            "see ~/proofs/clip.mp4",
            "~/proofs/clip.mp4",
            '"~/proofs/clip.mp4"',
            "(~/proofs/clip.mp4)",
            "out=~/1",
            "~/.config/demo",
            "~/_private",
            "~/-flag",
        ]
        for body_line in refused_lines:
            msg = f"feat(guard): sample commit (Item 202)\n\n{body_line}\n{self.VALID_R13}\n"
            p = os.path.join(self.tmp, "tilde_bad.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 1, f"expected refusal for {body_line!r}")
            self.assertIn(
                "line 3 holds a ~/ path; write a repo-relative path, or 'the private proof folder'",
                res.stdout,
            )
            self.assertNotIn("clip.mp4", res.stdout)

        # Applies to merge and revert messages too
        merge_errs = CHECKER.validate_message(
            "Merge branch 'item-x'\n\nsee ~/proofs/clip.mp4\n",
            merging=True,
        )
        self.assertTrue(merge_errs)
        self.assertIn("line 3 holds a ~/ path", "; ".join(merge_errs))

        fake_sha = "c" * 40
        revert_errs = CHECKER.validate_message(
            'Revert "feat(core): add feature (Item 2)"\n\n'
            f"This reverts commit {fake_sha}.\n"
            "see ~/proofs/clip.mp4\n",
            commit_subject=lambda h: "feat(core): add feature (Item 2)" if h == fake_sha else None,
        )
        self.assertTrue(revert_errs)
        self.assertIn("line 4 holds a ~/ path", "; ".join(revert_errs))

        # Passing twins
        allowed_lines = [
            "cp -p a b",
            "avoid ~/ in prose",
            "~/…",
            "foo~/bar",
        ]
        for body_line in allowed_lines:
            msg = f"feat(guard): sample commit (Item 202)\n\n{body_line}\n{self.VALID_R13}\n"
            p = os.path.join(self.tmp, "tilde_ok.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 0, f"unexpected refusal for {body_line!r}: {res.stdout}")

    def test_private_folder_name_refused_without_printing_name(self):
        refused_lines = [
            "Proof saved under Tenth_Spring_Private/item202_review/.",
            "TENTH_SPRING_PRIVATE",
            "see tenth_spring_private notes",
        ]
        for body_line in refused_lines:
            msg = f"feat(guard): sample commit (Item 202)\n\n{body_line}\n{self.VALID_R13}\n"
            p = os.path.join(self.tmp, "private_bad.txt")
            with open(p, "w", encoding="utf-8") as fh:
                fh.write(msg)
            res = self._run_checker(["--file", p])
            self.assertEqual(res.returncode, 1, f"expected refusal for {body_line!r}")
            self.assertIn(
                "line 3 names a private folder; write 'the private proof folder'",
                res.stdout,
            )
            self.assertNotIn("tenth_spring_private", res.stdout.lower())

        # Both ~/ path and private folder name trigger when combined
        both_msg = (
            "feat(guard): sample commit (Item 202)\n\n"
            "Clip in ~/Tenth_Spring_Private/item202_review/clip.mp4\n"
            f"{self.VALID_R13}\n"
        )
        both_errs = CHECKER.validate_message(both_msg)
        both_joined = "; ".join(both_errs)
        self.assertIn("line 3 holds a ~/ path", both_joined)
        self.assertIn("line 3 names a private folder", both_joined)
        self.assertNotIn("tenth_spring_private", both_joined.lower())
        self.assertNotIn("clip.mp4", both_joined)

        # Applies to merge and revert messages too
        merge_errs = CHECKER.validate_message(
            "Merge branch 'item-x'\n\nTenth_Spring_Private\n",
            merging=True,
        )
        self.assertTrue(merge_errs)
        self.assertNotIn("tenth_spring_private", "; ".join(merge_errs).lower())

    def test_revert_message_passes_without_r13_line(self):
        self._commit(f"feat(core): base commit (Item 1)\n\nWhy: base.\n{self.VALID_R13}\n")
        target_sha = self._commit(
            f"feat(core): feature to revert (Item 2)\n\nWhy: add feature.\n{self.VALID_R13}\n"
        )
        self._git(["revert", "--no-edit", target_sha])
        revert_msg = self._git(["show", "-s", "--format=%B", "HEAD"]).stdout
        self.assertNotIn("R13:", revert_msg)

        p = os.path.join(self.tmp, "revert_no_r13.txt")
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(revert_msg)
        res_file = self._run_checker(["--file", p])
        self.assertEqual(res_file.returncode, 0, res_file.stdout + res_file.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_file.stdout)

        res_range = self._run_checker(
            ["--repo-root", self.repo, "--range", f"{target_sha}..HEAD", "--exempt-ancestor", ""]
        )
        self.assertEqual(res_range.returncode, 0, res_range.stdout + res_range.stderr)
        self.assertIn("[COMMIT MSG OK] checked 1", res_range.stdout)

    def test_range_new_rules_exemption(self):
        old_no_r13 = self._commit(
            "feat(guard): pre-cutoff without r13 (Item 190)\n\nWhy: historical commit.\n"
        )
        old_private = self._commit(
            "feat(guard): pre-cutoff private ref (Item 186)\n\nSee ~/Tenth_Spring_Private/clip.mp4\n"
        )
        cutoff = self._commit(
            "feat(guard): cutoff commit (Item 192)\n\nWhy: last exempt commit.\n"
        )
        after_no_r13 = self._commit(
            "feat(guard): post-cutoff missing r13 (Item 203)\n\nWhy: forgot R13.\n"
        )
        after_ok = self._commit(
            f"feat(guard): post-cutoff ok (Item 204)\n\nWhy: has R13.\n{self.VALID_R13}\n"
        )

        # Up through cutoff passes when new_rules_exempt_through=cutoff
        res_cutoff_ok = self._run_checker(
            [
                "--repo-root",
                self.repo,
                "--range",
                cutoff,
                "--exempt-ancestor",
                "",
                "--path-exempt-through",
                "",
                "--new-rules-exempt-through",
                cutoff,
            ]
        )
        self.assertEqual(res_cutoff_ok.returncode, 0, res_cutoff_ok.stdout + res_cutoff_ok.stderr)
        self.assertIn("[COMMIT MSG OK] checked 3", res_cutoff_ok.stdout)

        # Full range through HEAD exempts old_no_r13..cutoff and catches only after_no_r13
        checked, failures = CHECKER.check_range(
            self.repo,
            "HEAD",
            exempt_ancestor="",
            path_exempt_through="",
            new_rules_exempt_through=cutoff,
        )
        self.assertEqual(checked, 5)
        self.assertEqual(len(failures), 1)
        self.assertEqual(failures[0][0], after_no_r13[:7])
        self.assertIn("the body has no line 'R13:", "; ".join(failures[0][1]))

        res_range_fail = self._run_checker(
            [
                "--repo-root",
                self.repo,
                "--range",
                "HEAD",
                "--exempt-ancestor",
                "",
                "--path-exempt-through",
                "",
                "--new-rules-exempt-through",
                cutoff,
            ]
        )
        self.assertEqual(res_range_fail.returncode, 1, res_range_fail.stdout + res_range_fail.stderr)
        self.assertIn(after_no_r13[:7], res_range_fail.stdout)
        self.assertNotIn(old_no_r13[:7], res_range_fail.stdout)
        self.assertNotIn(old_private[:7], res_range_fail.stdout)
        self.assertNotIn(cutoff[:7], res_range_fail.stdout)
        self.assertNotIn(after_ok[:7], res_range_fail.stdout)

        # Disabling exemption with "" fails all four commits without R13 and catches old_private
        res_disabled = self._run_checker(
            [
                "--repo-root",
                self.repo,
                "--range",
                "HEAD",
                "--exempt-ancestor",
                "",
                "--path-exempt-through",
                "",
                "--new-rules-exempt-through",
                "",
            ]
        )
        self.assertEqual(res_disabled.returncode, 1, res_disabled.stdout + res_disabled.stderr)
        for sha in (old_no_r13, old_private, cutoff, after_no_r13):
            self.assertIn(sha[:7], res_disabled.stdout)
        self.assertNotIn(after_ok[:7], res_disabled.stdout)
        self.assertNotIn("tenth_spring_private", res_disabled.stdout.lower())

        # Absent SHA exempts nothing
        _, failures_absent = CHECKER.check_range(
            self.repo,
            cutoff,
            exempt_ancestor="",
            path_exempt_through="",
            new_rules_exempt_through="f" * 40,
        )
        self.assertEqual(len(failures_absent), 3)

        # --file mode never exempts historical commits
        old_msg = self._git(["show", "-s", "--format=%B", old_no_r13]).stdout
        p_old = os.path.join(self.tmp, "old_file.txt")
        with open(p_old, "w", encoding="utf-8") as fh:
            fh.write(old_msg)
        res_file = self._run_checker(["--file", p_old])
        self.assertEqual(res_file.returncode, 1, res_file.stdout + res_file.stderr)

        # new_rules_exempt_through does NOT exempt Rule 1 (home-folder paths)
        home_sha = self._commit(
            "feat(guard): post-after commit with home path (Item 205)\n\n"
            "See /Users/example/secret.txt\n"
        )
        _, failures_rule1 = CHECKER.check_range(
            self.repo,
            f"{after_ok}..{home_sha}",
            exempt_ancestor="",
            path_exempt_through="",
            new_rules_exempt_through=home_sha,
        )
        self.assertEqual(len(failures_rule1), 1)
        self.assertEqual(failures_rule1[0][0], home_sha[:7])
        self.assertIn("holds a home-folder path", "; ".join(failures_rule1[0][1]))


if __name__ == "__main__":
    unittest.main()
