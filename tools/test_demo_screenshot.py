#!/usr/bin/env python3
"""
tools/test_demo_screenshot.py — Regression tests for tools/demo_screenshot.py wrapper.
Contract: docs/implementation_plan_world_generation.md §7.4 & docs/agent_execution_guide.md §6
"""

import contextlib
import io
import os
import subprocess
import sys
import unittest

class TestDemoScreenshotWrapper(unittest.TestCase):
    def setUp(self):
        self.repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        self.wrapper_path = os.path.join(self.repo_root, "tools", "demo_screenshot.py")

    def test_refuse_in_repo_relative_path(self):
        """Assert wrapper refuses in-repo relative path with exit code 2."""
        res = subprocess.run(
            [sys.executable, "-I", self.wrapper_path, "--out-dir", "game"],
            cwd=self.repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        self.assertEqual(res.returncode, 2, f"Expected exit code 2, got {res.returncode}")
        self.assertIn("must be outside the repository", res.stderr)

    def test_refuse_in_repo_absolute_path(self):
        """Assert wrapper refuses in-repo absolute path with exit code 2."""
        in_repo_abs = os.path.join(self.repo_root, "screens")
        res = subprocess.run(
            [sys.executable, "-I", self.wrapper_path, "--out-dir", in_repo_abs],
            cwd=self.repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        self.assertEqual(res.returncode, 2, f"Expected exit code 2, got {res.returncode}")
        self.assertIn("must be outside the repository", res.stderr)

    def test_help_exits_zero(self):
        """Assert --help prints usage and exits 0."""
        res = subprocess.run(
            [sys.executable, "-I", self.wrapper_path, "--help"],
            cwd=self.repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        self.assertEqual(res.returncode, 0)
        self.assertIn("--out-dir", res.stdout)
        self.assertIn("--demo-dir", res.stdout)
        self.assertIn("--focus", res.stdout)
        self.assertIn("--filename", res.stdout)
        self.assertIn("--timeout", res.stdout)
        self.assertIn("--area", res.stdout)
        self.assertIn("--resolution", res.stdout)

    def test_timeout_is_forwarded_and_exit_3_is_passed_on(self):
        """Item 25b: --timeout reaches the game, and the game's exit code 3 (a stalled capture) ends the wrapper with 3."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=3)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = ["demo_screenshot.py", "--out-dir", out_dir, "--zoom", "0.0625", "--timeout", "7"]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 3)
        self.assertEqual(len(seen), 1)
        self.assertIn("--timeout=7", seen[0])

    def test_timeout_is_not_forwarded_when_not_given(self):
        """Without --timeout the game's own default (120 s) applies."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=3)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = ["demo_screenshot.py", "--out-dir", out_dir]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit), \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertFalse(any(a.startswith("--timeout") for a in seen[0]))
        self.assertIn("1280x720", seen[0])

    def test_area_resolution_and_zoom_half_forwarded(self):
        """Item 48b: --area, --resolution, and --zoom 0.5 reach Godot cleanly."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=2)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = [
                "demo_screenshot.py",
                "--out-dir", out_dir,
                "--area", "camp:washington-dc",
                "--zoom", "0.5",
                "--resolution", "1600x1056",
            ]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(len(seen), 1)
        self.assertIn("1600x1056", seen[0])
        self.assertIn("--zoom=0.5", seen[0])
        self.assertIn("--area=camp:washington-dc", seen[0])

    def test_screen_board_forwarded(self):
        """Item 50: --screen board forwards --screen=board and defaults to shot_board.png."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=2)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = ["demo_screenshot.py", "--out-dir", out_dir, "--screen", "board"]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(len(seen), 1)
        self.assertIn("--screen=board", seen[0])
        self.assertTrue(any(a.endswith("shot_board.png") for a in seen[0]))

    def test_first_screens_forwarded(self):
        """Decision 170: --screen title, opening and home_pick are passed on, and each gets a picture of its own name."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        for screen in ("title", "opening", "home_pick"):
            seen = []

            def fake_run(cmd, **kwargs):
                seen.append(cmd)
                return mock.Mock(returncode=2)

            with tempfile.TemporaryDirectory() as out_dir:
                argv = ["demo_screenshot.py", "--out-dir", out_dir, "--screen", screen]
                with mock.patch.object(sys, "argv", argv), \
                        mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                        mock.patch.object(module.subprocess, "run", fake_run):
                    with self.assertRaises(SystemExit), \
                            contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                        module.main()
            self.assertEqual(len(seen), 1)
            self.assertIn(f"--screen={screen}", seen[0])
            self.assertTrue(any(a.endswith(f"shot_{screen}.png") for a in seen[0]))

    def test_screen_city_forwarded(self):
        """Item 53: --screen city forwards --screen=city and defaults to shot_city.png."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=2)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = ["demo_screenshot.py", "--out-dir", out_dir, "--screen", "city"]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(len(seen), 1)
        self.assertIn("--screen=city", seen[0])
        self.assertTrue(any(a.endswith("shot_city.png") for a in seen[0]))

    def test_interior_and_floor_forwarded(self):
        """Item 57: --interior and --floor forward cleanly and default to shot_interior_<slug>_f<n>.png."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=2)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = ["demo_screenshot.py", "--out-dir", out_dir, "--interior", "dc:washington-monument", "--floor", "2"]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(len(seen), 1)
        self.assertIn("--interior=dc:washington-monument", seen[0])
        self.assertIn("--floor=2", seen[0])
        self.assertTrue(any(a.endswith("shot_interior_dc_washington-monument_f2.png") for a in seen[0]))

    def test_interior_view_and_fallback_forwarded(self):
        """Item 61: --interior-view and --interior-fallback forward cleanly."""
        import importlib.util
        import tempfile
        from unittest import mock

        spec = importlib.util.spec_from_file_location("demo_screenshot_under_test", self.wrapper_path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)

        seen = []

        def fake_run(cmd, **kwargs):
            seen.append(cmd)
            return mock.Mock(returncode=2)

        with tempfile.TemporaryDirectory() as out_dir:
            argv = [
                "demo_screenshot.py", "--out-dir", out_dir,
                "--interior", "dc:library-of-congress", "--floor", "0",
                "--interior-view", "door", "--interior-fallback",
            ]
            with mock.patch.object(sys, "argv", argv), \
                    mock.patch.dict(os.environ, {"TENTH_SPRING_MEMGUARD_HELD": "1"}), \
                    mock.patch.object(module.subprocess, "run", fake_run):
                with self.assertRaises(SystemExit) as raised, \
                        contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                    module.main()
        self.assertEqual(raised.exception.code, 2)
        self.assertEqual(len(seen), 1)
        self.assertIn("--interior-view=door", seen[0])
        self.assertIn("--interior-fallback", seen[0])

if __name__ == "__main__":
    unittest.main()
