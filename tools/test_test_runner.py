#!/usr/bin/env python3
"""Unit tests for game/tests/test_runner.py timeouts, process-group stop, and self-test guard (Item 148 / F146)."""

from __future__ import annotations

import importlib.util
import io
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
import uuid
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
MEMGUARD_PATH = REPO_ROOT / "tools" / "memguard.py"
TEST_RUNNER_PATH = REPO_ROOT / "game" / "tests" / "test_runner.py"


def _load_test_runner():
    spec = importlib.util.spec_from_file_location("tenth_spring_test_runner", str(TEST_RUNNER_PATH))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {TEST_RUNNER_PATH}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _find_matching_pids(marker: str) -> list[tuple[int, str]]:
    """Returns (pid, args) for every live process whose command line holds marker."""
    out = subprocess.check_output(["ps", "-A", "-ww", "-o", "pid=,args="], text=True)
    matches: list[tuple[int, str]] = []
    self_pid = os.getpid()
    for line in out.splitlines():
        if marker not in line:
            continue
        parts = line.strip().split(None, 1)
        if not parts or not parts[0].isdigit():
            continue
        pid = int(parts[0])
        if pid == self_pid:
            continue
        matches.append((pid, parts[1] if len(parts) > 1 else ""))
    return matches


def _force_kill_marker(marker: str) -> None:
    for pid, _ in _find_matching_pids(marker):
        try:
            os.kill(pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass


def _isolated_memguard_env(tmp_dir: Path) -> dict[str, str]:
    env = os.environ.copy()
    env.pop("TENTH_SPRING_MEMGUARD_HELD", None)
    env["TENTH_SPRING_LOCK_DIR"] = str(tmp_dir / "locks")
    env["TENTH_SPRING_LOG_DIR"] = str(tmp_dir / "logs")
    return env


def _guarded_sleep_cmd(ready_file: Path, marker: str, seconds: int = 60) -> list[str]:
    # Uses measured 0.5 GiB step 'demo_import' so CI runners (14-16 GiB) admit immediately.
    sleeper_code = (
        "import pathlib, sys, time; "
        "pathlib.Path(sys.argv[1]).write_text('started', encoding='utf-8'); "
        f"time.sleep({int(seconds)})"
    )
    return [
        sys.executable,
        "-I",
        str(MEMGUARD_PATH),
        "run",
        "demo_import",
        "--",
        sys.executable,
        "-c",
        sleeper_code,
        str(ready_file),
        marker,
    ]


class TestRunnerGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.runner = _load_test_runner()

    def test_timeout_constants_and_source_audit(self) -> None:
        self.assertEqual(self.runner.GODOT_STEP_TIMEOUT_S, 900)
        self.assertEqual(self.runner.GODOT_STEP_KILL_GRACE_S, 15)
        source = TEST_RUNNER_PATH.read_text(encoding="utf-8")
        self.assertNotIn("timeout=300", source)
        self.assertEqual(source.count("timeout=120"), 2)

    def test_run_godot_step_normal_completion(self) -> None:
        buf = io.StringIO()
        cmd = [
            sys.executable,
            "-c",
            "import sys; print('hello_out'); print('hello_err', file=sys.stderr)",
        ]
        with redirect_stdout(buf):
            res = self.runner.run_godot_step("ok_step", cmd, cwd=str(REPO_ROOT), timeout_s=10)
        printed = buf.getvalue()
        self.assertFalse(res.timed_out)
        self.assertEqual(res.returncode, 0)
        self.assertIn("hello_out", res.stdout)
        self.assertIn("hello_err", res.stderr)
        self.assertGreaterEqual(res.elapsed_s, 0.0)
        self.assertLess(res.elapsed_s, 10.0)
        self.assertRegex(printed, r"^\[GODOT STEP\] ok_step [0-9]+\.[0-9]s$", printed.strip())

        buf_fail = io.StringIO()
        cmd_fail = [sys.executable, "-c", "import sys; print('boom'); sys.exit(7)"]
        with redirect_stdout(buf_fail):
            res_fail = self.runner.run_godot_step("rc7_step", cmd_fail, cwd=str(REPO_ROOT), timeout_s=10)
        self.assertFalse(res_fail.timed_out)
        self.assertEqual(res_fail.returncode, 7)
        self.assertIn("boom", res_fail.stdout)
        self.assertIn("[GODOT STEP] rc7_step ", buf_fail.getvalue())

    def test_run_godot_step_overrun_stops_guarded_sleeper(self) -> None:
        marker = f"TS_OVERRUN_DIRECT_{uuid.uuid4().hex}"
        with tempfile.TemporaryDirectory() as td:
            tmp_dir = Path(td)
            ready_file = tmp_dir / "ready"
            cmd = _guarded_sleep_cmd(ready_file, marker, seconds=60)
            env = _isolated_memguard_env(tmp_dir)
            buf = io.StringIO()
            t0 = time.monotonic()
            try:
                with redirect_stdout(buf):
                    res = self.runner.run_godot_step(
                        "overrun_direct",
                        cmd,
                        cwd=str(REPO_ROOT),
                        env=env,
                        timeout_s=2,
                    )
                wall_s = time.monotonic() - t0
                printed = buf.getvalue()
                self.assertTrue(ready_file.is_file(), "memguard did not spawn sleeper before 2s timeout")
                self.assertTrue(res.timed_out)
                self.assertEqual(res.returncode, 1)
                self.assertLess(wall_s, 20.0)
                self.assertIn("[GODOT STEP] overrun_direct ", printed)
                self.assertIn("[TEST RUNNER FAIL] overrun_direct passed its 2-second limit", printed)
                survivors = _find_matching_pids(marker)
                self.assertEqual(survivors, [], f"Leaked process(es) after timeout: {survivors}")
            finally:
                _force_kill_marker(marker)

    def test_run_godot_step_overrun_stops_wrapped_guarded_sleeper(self) -> None:
        """Mirrors tools/godot.py -> tools/memguard.py -> godot 3-process tree."""
        marker = f"TS_OVERRUN_WRAPPED_{uuid.uuid4().hex}"
        with tempfile.TemporaryDirectory() as td:
            tmp_dir = Path(td)
            ready_file = tmp_dir / "ready"
            inner_cmd = _guarded_sleep_cmd(ready_file, marker, seconds=60)
            wrapper_code = "import subprocess, sys; sys.exit(subprocess.run(sys.argv[1:]).returncode)"
            cmd = [sys.executable, "-I", "-c", wrapper_code, *inner_cmd]
            env = _isolated_memguard_env(tmp_dir)
            buf = io.StringIO()
            t0 = time.monotonic()
            try:
                with redirect_stdout(buf):
                    res = self.runner.run_godot_step(
                        "overrun_wrapped",
                        cmd,
                        cwd=str(REPO_ROOT),
                        env=env,
                        timeout_s=2,
                    )
                wall_s = time.monotonic() - t0
                printed = buf.getvalue()
                self.assertTrue(ready_file.is_file(), "wrapped memguard did not spawn sleeper before 2s timeout")
                self.assertTrue(res.timed_out)
                self.assertEqual(res.returncode, 1)
                self.assertLess(wall_s, 20.0)
                self.assertIn("[GODOT STEP] overrun_wrapped ", printed)
                self.assertIn("[TEST RUNNER FAIL] overrun_wrapped passed its 2-second limit", printed)
                survivors = _find_matching_pids(marker)
                self.assertEqual(survivors, [], f"Leaked process(es) after wrapped timeout: {survivors}")
            finally:
                _force_kill_marker(marker)

    def test_run_godot_step_escalates_to_sigkill_when_sigterm_ignored(self) -> None:
        marker = f"TS_OVERRUN_SIGKILL_{uuid.uuid4().hex}"
        with tempfile.TemporaryDirectory() as td:
            tmp_dir = Path(td)
            ready_file = tmp_dir / "ready"
            code = (
                "import pathlib, signal, sys, time; "
                "signal.signal(signal.SIGTERM, signal.SIG_IGN); "
                "pathlib.Path(sys.argv[1]).write_text('started', encoding='utf-8'); "
                "time.sleep(60)"
            )
            cmd = [sys.executable, "-c", code, str(ready_file), marker]
            buf = io.StringIO()
            t0 = time.monotonic()
            try:
                with redirect_stdout(buf):
                    res = self.runner.run_godot_step(
                        "sigkill_step",
                        cmd,
                        cwd=str(REPO_ROOT),
                        timeout_s=1,
                        kill_grace_s=1,
                    )
                wall_s = time.monotonic() - t0
                printed = buf.getvalue()
                self.assertTrue(ready_file.is_file(), "child did not start before 1s timeout")
                self.assertTrue(res.timed_out)
                self.assertEqual(res.returncode, 1)
                self.assertLess(wall_s, 10.0)
                self.assertIn("[TEST RUNNER FAIL] sigkill_step passed its 1-second limit", printed)
                survivors = _find_matching_pids(marker)
                self.assertEqual(survivors, [], f"Process survived SIGKILL escalation: {survivors}")
            finally:
                _force_kill_marker(marker)

    def test_check_selftest_output_accepts_only_standalone_lines(self) -> None:
        good = (
            "Godot Engine v4.3.stable\n"
            "FAIL harness_selftest\n"
            "TIME harness_selftest 2\n"
            "PASS real_save_untouched\n"
            "TIME real_save_untouched 1\n"
        )
        ok, err = self.runner.check_selftest_output(1, good)
        self.assertTrue(ok, err)

        # Wrong exit code
        ok_rc, _ = self.runner.check_selftest_output(0, good)
        self.assertFalse(ok_rc)

        # Single extra PASS line rejected
        extra_one = "PASS tile_synth2_test\n" + good
        ok_one, err_one = self.runner.check_selftest_output(1, extra_one)
        self.assertFalse(ok_one)
        self.assertIn("extra=1", err_one)

        # Pre-Item-148 output (74 extra PASS lines + PASS real_save_untouched = 75 PASS lines) rejected
        extra_74 = "\n".join(f"PASS fake_{i:02d}_test" for i in range(74)) + "\n" + good
        ok_74, err_74 = self.runner.check_selftest_output(1, extra_74)
        self.assertFalse(ok_74)
        self.assertIn("extra=74", err_74)

        # Missing real_save_untouched or FAIL real_save_untouched rejected
        ok_miss, _ = self.runner.check_selftest_output(1, "FAIL harness_selftest\n")
        self.assertFalse(ok_miss)
        ok_save_fail, _ = self.runner.check_selftest_output(
            1, "FAIL harness_selftest\nFAIL real_save_untouched\n"
        )
        self.assertFalse(ok_save_fail)

        # Extra FAIL line and duplicates rejected
        ok_dup, _ = self.runner.check_selftest_output(1, good + "PASS real_save_untouched\n")
        self.assertFalse(ok_dup)
        ok_efail, _ = self.runner.check_selftest_output(1, good + "FAIL other_test\n")
        self.assertFalse(ok_efail)

    def test_parse_and_print_slowest_tests(self) -> None:
        sample = "\n".join([
            "PASS alpha_test",
            "TIME alpha_test 120",
            "PASS beta_test",
            "TIME beta_test 500",
            "TIME gamma_test 500",
            "TIME delta_test 50",
            "TIME epsilon_test 9800",
            "TIME zeta_test 42",
            "TIME eta_test 1234",
            "TIME malformed_not_int abc",
            "TIME too_short",
            "PASS real_save_untouched",
            "TIME real_save_untouched 1",
        ])
        parsed = self.runner.parse_test_timings(sample)
        self.assertEqual(len(parsed), 8)
        buf = io.StringIO()
        with redirect_stdout(buf):
            top5 = self.runner.print_slowest_tests(sample, count=5)
        self.assertEqual(
            top5,
            [
                ("epsilon_test", 9800),
                ("eta_test", 1234),
                ("beta_test", 500),
                ("gamma_test", 500),
                ("alpha_test", 120),
            ],
        )
        self.assertEqual(
            buf.getvalue().splitlines(),
            [
                "[SLOWEST] epsilon_test 9800",
                "[SLOWEST] eta_test 1234",
                "[SLOWEST] beta_test 500",
                "[SLOWEST] gamma_test 500",
                "[SLOWEST] alpha_test 120",
            ],
        )

    def test_map_tests_run_in_steps_however_many_cities_there_are(self) -> None:
        cities = [f"caricature_city_{n}_test" for n in range(1, 31)]
        parts = self.runner.build_godot_test_parts(["world_clock_test", "real_save_untouched", "interior_map_test"] + cities)
        self.assertEqual(
            list(parts),
            ["godot_tests_maps", "godot_tests_maps_2", "godot_tests_maps_3", "godot_tests_maps_4", "godot_tests_maps_5",
             "godot_tests_rooms", "godot_tests_core"],
        )
        steps = [names for step, names in parts.items() if step.startswith("godot_tests_maps")]
        self.assertEqual([name for names in steps for name in names], cities)
        self.assertLessEqual(max(len(names) for names in steps), 7)
        self.assertEqual(parts["godot_tests_core"], ["world_clock_test"])
        self.assertEqual(list(self.runner.build_godot_test_parts(["world_clock_test"])),
                         ["godot_tests_maps", "godot_tests_rooms", "godot_tests_core"])

    def test_godot_test_parts_partition_expected(self) -> None:
        expected = list(self.runner.EXPECTED)
        parts = self.runner.GODOT_TEST_PARTS
        map_steps = [name for name in parts if name.startswith("godot_tests_maps")]
        self.assertEqual(list(parts.keys()), map_steps + ["godot_tests_rooms", "godot_tests_core"])
        expected_without_save = [name for name in expected if name != "real_save_untouched"]
        seen: list[str] = []
        for part_name, names in parts.items():
            self.assertTrue(names, f"{part_name} must not be empty")
            self.assertNotIn("real_save_untouched", names)
            seen.extend(names)
        self.assertEqual(len(seen), len(set(seen)), "Duplicate test across GODOT_TEST_PARTS")
        self.assertEqual(set(seen), set(expected_without_save))
        self.assertEqual(len(seen), len(expected_without_save))

        maps = [name for step in map_steps for name in parts[step]]
        rooms = parts["godot_tests_rooms"]
        core = parts["godot_tests_core"]
        self.assertTrue(all(name.startswith("caricature_") for name in maps))
        self.assertEqual(
            set(maps),
            {name for name in expected_without_save if name.startswith("caricature_")},
        )
        self.assertTrue(all(name.startswith(("interior_", "subway_")) for name in rooms))
        self.assertEqual(
            set(rooms),
            {name for name in expected_without_save if name.startswith(("interior_", "subway_"))},
        )
        self.assertFalse(
            any(name.startswith(("caricature_", "interior_", "subway_")) for name in core)
        )

    def test_check_test_files_match_expected(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp_tests = Path(td)
            for name in self.runner.EXPECTED:
                if name == "real_save_untouched":
                    continue
                (tmp_tests / f"{name}.gd").write_text("extends Node\n", encoding="utf-8")
            (tmp_tests / "test_main.gd").write_text("extends Node\n", encoding="utf-8")
            (tmp_tests / "harness_selftest.gd").write_text("extends Node\n", encoding="utf-8")
            ok_match, err_match = self.runner.check_test_files_match_expected(
                str(tmp_tests), self.runner.EXPECTED
            )
            self.assertTrue(ok_match, err_match)

            scratch = tmp_tests / "zz_scratch_test.gd"
            scratch.write_text("", encoding="utf-8")
            ok_extra, err_extra = self.runner.check_test_files_match_expected(
                str(tmp_tests), self.runner.EXPECTED
            )
            self.assertFalse(ok_extra)
            self.assertIn("[TEST RUNNER FAIL] test files and EXPECTED differ:", err_extra)
            self.assertIn("zz_scratch_test", err_extra)

            scratch.unlink()
            (tmp_tests / "subway_line_test.gd").unlink()
            ok_missing, err_missing = self.runner.check_test_files_match_expected(
                str(tmp_tests), self.runner.EXPECTED
            )
            self.assertFalse(ok_missing)
            self.assertIn("subway_line_test", err_missing)

    def test_check_godot_part_output_and_union(self) -> None:
        part_name = "godot_tests_rooms"
        part_tests = ["interior_dc_test", "subway_line_test"]
        good_out = (
            "PASS interior_dc_test\n"
            "TIME interior_dc_test 10\n"
            "PASS subway_line_test\n"
            "TIME subway_line_test 20\n"
            "PASS real_save_untouched\n"
            "TIME real_save_untouched 1\n"
        )
        ok_good, err_good = self.runner.check_godot_part_output(part_name, part_tests, 0, good_out)
        self.assertTrue(ok_good, err_good)

        missing_pass_out = (
            "PASS interior_dc_test\n"
            "TIME interior_dc_test 10\n"
            "PASS real_save_untouched\n"
            "TIME real_save_untouched 1\n"
        )
        ok_miss, err_miss = self.runner.check_godot_part_output(
            part_name, part_tests, 0, missing_pass_out
        )
        self.assertFalse(ok_miss)
        self.assertIn(part_name, err_miss)
        self.assertIn("subway_line_test", err_miss)

        ok_rc, err_rc = self.runner.check_godot_part_output(part_name, part_tests, 1, good_out)
        self.assertFalse(ok_rc)
        self.assertIn(part_name, err_rc)

        ok_se, err_se = self.runner.check_godot_part_output(
            part_name, part_tests, 0, good_out + "SCRIPT ERROR: bad\n"
        )
        self.assertFalse(ok_se)
        self.assertIn(part_name, err_se)

        ok_fail, err_fail = self.runner.check_godot_part_output(
            part_name, part_tests, 0, good_out + "FAIL subway_line_test\n"
        )
        self.assertFalse(ok_fail)
        self.assertIn(part_name, err_fail)

        # Union check across all parts catches dropped test
        all_expected = list(self.runner.EXPECTED)
        ok_u, err_u = self.runner.check_parts_union(all_expected, all_expected)
        self.assertTrue(ok_u, err_u)
        dropped = [name for name in all_expected if name != "subway_line_test"]
        ok_drop, err_drop = self.runner.check_parts_union(dropped, all_expected)
        self.assertFalse(ok_drop)
        self.assertIn("subway_line_test", err_drop)


class TestRunnerUserDirTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.runner = _load_test_runner()

    def _expected_host_path(self, app_name: str, xdg_dir: Path, appdata_dir: Path) -> str:
        if sys.platform.startswith("linux"):
            return os.path.join(str(xdg_dir), "godot", "app_userdata", app_name)
        if sys.platform == "darwin":
            return os.path.join(
                os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                app_name,
            )
        if sys.platform == "win32":
            return os.path.join(str(appdata_dir), "Godot", "app_userdata", app_name)
        return os.path.join(str(xdg_dir), "godot", "app_userdata", app_name)

    def test_renamed_project_godot_host_platform(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            proj = tmp / "project.godot"
            proj.write_text(
                'config_version=5\n\n[application]\n\n'
                'config/name="Tenth Spring Item153 Test"\n'
                'run/main_scene="res://scenes/main.tscn"\n',
                encoding="utf-8",
            )
            xdg_dir = tmp / "xdg_data"
            appdata_dir = tmp / "appdata"
            with mock.patch.dict(
                os.environ,
                {"XDG_DATA_HOME": str(xdg_dir), "APPDATA": str(appdata_dir)},
                clear=False,
            ):
                got = self.runner.get_godot_user_dir(str(proj))
            expected = self._expected_host_path("Tenth Spring Item153 Test", xdg_dir, appdata_dir)
            self.assertEqual(got, expected)
            self.assertTrue(got.endswith(os.path.join("app_userdata", "Tenth Spring Item153 Test")))

    def test_renamed_project_godot_all_platforms(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            proj = tmp / "project.godot"
            proj.write_text(
                'config_version=5\n\n[application]\n\nconfig/name="Tenth Spring Item153 Test"\n',
                encoding="utf-8",
            )
            xdg_dir = tmp / "xdg_data"
            appdata_dir = tmp / "appdata"

            with mock.patch.object(sys, "platform", "darwin"):
                got_mac = self.runner.get_godot_user_dir(str(proj))
            self.assertEqual(
                got_mac,
                os.path.join(
                    os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                    "Tenth Spring Item153 Test",
                ),
            )

            with (
                mock.patch.object(sys, "platform", "linux"),
                mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(xdg_dir)}, clear=False),
            ):
                got_linux_xdg = self.runner.get_godot_user_dir(str(proj))
            self.assertEqual(
                got_linux_xdg,
                os.path.join(str(xdg_dir), "godot", "app_userdata", "Tenth Spring Item153 Test"),
            )

            env_no_xdg = {k: v for k, v in os.environ.items() if k != "XDG_DATA_HOME"}
            with (
                mock.patch.object(sys, "platform", "linux"),
                mock.patch.dict(os.environ, env_no_xdg, clear=True),
            ):
                got_linux_default = self.runner.get_godot_user_dir(str(proj))
            self.assertEqual(
                got_linux_default,
                os.path.join(
                    os.path.expanduser("~/.local/share"),
                    "godot",
                    "app_userdata",
                    "Tenth Spring Item153 Test",
                ),
            )

            with (
                mock.patch.object(sys, "platform", "win32"),
                mock.patch.dict(os.environ, {"APPDATA": str(appdata_dir)}, clear=False),
            ):
                got_win = self.runner.get_godot_user_dir(str(proj))
            self.assertEqual(
                got_win,
                os.path.join(str(appdata_dir), "Godot", "app_userdata", "Tenth Spring Item153 Test"),
            )

    def test_missing_name_or_wrong_section_falls_back_to_tenth_spring(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            xdg_dir = tmp / "xdg_data"
            appdata_dir = tmp / "appdata"
            cases = [
                'config_version=5\n\n[application]\nrun/main_scene="res://scenes/main.tscn"\n\n'
                '[display]\nconfig/name="Wrong Section Name"\n',
                '[application]\n; config/name="Commented Out"\nconfig/name=""\n',
            ]
            for idx, content in enumerate(cases):
                proj = tmp / f"project_{idx}.godot"
                proj.write_text(content, encoding="utf-8")
                with mock.patch.dict(
                    os.environ,
                    {"XDG_DATA_HOME": str(xdg_dir), "APPDATA": str(appdata_dir)},
                    clear=False,
                ):
                    got = self.runner.get_godot_user_dir(str(proj))
                self.assertEqual(
                    got,
                    self._expected_host_path("Tenth Spring", xdg_dir, appdata_dir),
                )
                with (
                    mock.patch.object(sys, "platform", "linux"),
                    mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(xdg_dir)}, clear=False),
                ):
                    self.assertEqual(
                        self.runner.get_godot_user_dir(str(proj)),
                        os.path.join(str(xdg_dir), "godot", "app_userdata", "Tenth Spring"),
                    )
                with mock.patch.object(sys, "platform", "darwin"):
                    self.assertEqual(
                        self.runner.get_godot_user_dir(str(proj)),
                        os.path.join(
                            os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                            "Tenth Spring",
                        ),
                    )

    def test_missing_project_godot_falls_back_to_tenth_spring(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            missing = tmp / "no_such_dir" / "project.godot"
            xdg_dir = tmp / "xdg_data"
            appdata_dir = tmp / "appdata"
            with mock.patch.dict(
                os.environ,
                {"XDG_DATA_HOME": str(xdg_dir), "APPDATA": str(appdata_dir)},
                clear=False,
            ):
                got = self.runner.get_godot_user_dir(str(missing))
            self.assertEqual(got, self._expected_host_path("Tenth Spring", xdg_dir, appdata_dir))
            with (
                mock.patch.object(sys, "platform", "linux"),
                mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(xdg_dir)}, clear=False),
            ):
                self.assertEqual(
                    self.runner.get_godot_user_dir(str(missing)),
                    os.path.join(str(xdg_dir), "godot", "app_userdata", "Tenth Spring"),
                )

    def test_zero_arg_reads_repo_project_godot(self) -> None:
        proj_path = REPO_ROOT / "game" / "project.godot"
        expected_name = "Tenth Spring"
        in_app = False
        for raw_line in proj_path.read_text(encoding="utf-8").splitlines():
            s = raw_line.strip()
            if s.startswith("[") and s.endswith("]"):
                in_app = s == "[application]"
            elif in_app and s.startswith('config/name="') and s.endswith('"'):
                expected_name = s[len('config/name="'):-1]
                break
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            xdg_dir = tmp / "xdg_data"
            appdata_dir = tmp / "appdata"
            with mock.patch.dict(
                os.environ,
                {"XDG_DATA_HOME": str(xdg_dir), "APPDATA": str(appdata_dir)},
                clear=False,
            ):
                got = self.runner.get_godot_user_dir()
            self.assertEqual(got, self._expected_host_path(expected_name, xdg_dir, appdata_dir))


if __name__ == "__main__":
    unittest.main()
