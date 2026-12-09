#!/usr/bin/env python3
"""
tools/test_check_commit_msgs.py — Unit tests for tools/check_commit_msgs.py (Item 170 / F160).
Uses strictly synthetic messages and throwaway git repositories.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.abspath(os.path.join(os.path.dirname(__file__), "check_commit_msgs.py"))


class TestCheckCommitMsgs(unittest.TestCase):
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
        )
        good_finding = (
            "fix(battle): stop secondary inheritance bug (F156)\n"
            "\n"
            "Why: move effects must not leak into ability callbacks.\n"
        )
        good_split = (
            "feat(quests): run neighbourhood quests as designed (Item 165a)\n"
            "\n"
            "Why: first half of the neighbourhood quest flow.\n"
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
        )
        self._git(["checkout", "-q", cur_branch])
        self._commit(
            "chore(guard): main branch commit (Item 170)\n"
            "\n"
            "Why: create divergence for merge test.\n"
        )
        self._git(["merge", "--no-ff", "-q", "side", "-m", "Merge branch 'side'"])
        res_merge = self._run_checker(
            ["--repo-root", self.repo, "--range", "HEAD", "--exempt-ancestor", exempt_tip]
        )
        self.assertEqual(res_merge.returncode, 0, res_merge.stdout + res_merge.stderr)
        self.assertIn("[COMMIT MSG OK] checked 3", res_merge.stdout)


if __name__ == "__main__":
    unittest.main()
