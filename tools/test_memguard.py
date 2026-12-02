#!/usr/bin/env python3
"""
Unit and regression tests for Developer Tooling Memory Guard (tools/memguard.py).
Contract: docs/design_memory_and_resources.md §4

Tests the 15 cases listed in design_memory_and_resources.md §4 (11-15: parallel steps, the ledger, and
--admit-timeout).
"""

import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEMGUARD_PATH = os.path.join(REPO_ROOT, "tools", "memguard.py")

sys.path.insert(0, os.path.join(REPO_ROOT, "tools"))
import memguard


class TestMemguard(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp(prefix="memguard_test_")
        self.lock_dir = os.path.join(self.test_dir, "locks")
        os.makedirs(self.lock_dir, exist_ok=True)
        self.orig_lock_env = os.environ.get("TENTH_SPRING_LOCK_DIR")
        self.orig_held_env = os.environ.get("TENTH_SPRING_MEMGUARD_HELD")
        self.orig_wrapper_env = os.environ.get("TENTH_SPRING_GODOT_VIA_WRAPPER")
        os.environ["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        if "TENTH_SPRING_MEMGUARD_HELD" in os.environ:
            del os.environ["TENTH_SPRING_MEMGUARD_HELD"]
        if "TENTH_SPRING_GODOT_VIA_WRAPPER" in os.environ:
            del os.environ["TENTH_SPRING_GODOT_VIA_WRAPPER"]
        memguard.reset_injections()

    def tearDown(self):
        memguard.reset_injections()
        if self.orig_lock_env is not None:
            os.environ["TENTH_SPRING_LOCK_DIR"] = self.orig_lock_env
        else:
            os.environ.pop("TENTH_SPRING_LOCK_DIR", None)
        if self.orig_held_env is not None:
            os.environ["TENTH_SPRING_MEMGUARD_HELD"] = self.orig_held_env
        else:
            os.environ.pop("TENTH_SPRING_MEMGUARD_HELD", None)
        if self.orig_wrapper_env is not None:
            os.environ["TENTH_SPRING_GODOT_VIA_WRAPPER"] = self.orig_wrapper_env
        else:
            os.environ.pop("TENTH_SPRING_GODOT_VIA_WRAPPER", None)
        shutil.rmtree(self.test_dir, ignore_errors=True)

    def test_case_1_admits_when_room(self):
        """Case 1: Admits when there is room."""
        # 20 GiB available, 64 GiB total, normal pressure
        memguard.set_memory_reader(
            lambda: memguard.MemoryInfo(
                available_bytes=20 * (1024**3),
                total_bytes=64 * (1024**3),
                pressure_level=1
            )
        )
        cmd = [sys.executable, "-c", "import sys; sys.exit(0)"]
        code = memguard.run_guarded("test_c1", cmd, override_budget_gib=1.0)
        self.assertEqual(code, 0)

        # Check log
        log_file = memguard.get_log_file()
        self.assertTrue(os.path.isfile(log_file))
        with open(log_file, "r", encoding="utf-8") as f:
            lines = [json.loads(l) for l in f if l.strip()]
        self.assertTrue(any(rec["step"] == "test_c1" and rec["outcome"] == "ok" for rec in lines))

    def test_case_2_waits_then_admits(self):
        """Case 2: Waits, then admits when memory frees up."""
        call_count = [0]

        def memory_sequence():
            call_count[0] += 1
            if call_count[0] <= 1:
                # Initially insufficient (1 GiB available, need 1 GiB budget + 6.4 GiB floor)
                return memguard.MemoryInfo(
                    available_bytes=1 * (1024**3),
                    total_bytes=64 * (1024**3),
                    pressure_level=1
                )
            # Then sufficient
            return memguard.MemoryInfo(
                available_bytes=20 * (1024**3),
                total_bytes=64 * (1024**3),
                pressure_level=1
            )

        memguard.set_memory_reader(memory_sequence)
        cmd = [sys.executable, "-c", "import sys; sys.exit(0)"]
        code = memguard.run_guarded("test_c2", cmd, override_budget_gib=1.0, poll_seconds=0.05)
        self.assertEqual(code, 0)
        self.assertGreaterEqual(call_count[0], 2)

        # Check log waited_ms
        log_file = memguard.get_log_file()
        with open(log_file, "r", encoding="utf-8") as f:
            records = [json.loads(l) for l in f if l.strip()]
        c2_records = [r for r in records if r["step"] == "test_c2"]
        self.assertTrue(c2_records)
        self.assertGreater(c2_records[-1]["waited_ms"], 0)

    def test_case_3_times_out_with_exit_75(self):
        """Case 3: Times out with exit 75 and exact message."""
        # Always insufficient memory
        memguard.set_memory_reader(
            lambda: memguard.MemoryInfo(
                available_bytes=1 * (1024**3),
                total_bytes=64 * (1024**3),
                pressure_level=1
            )
        )
        cmd = [sys.executable, "-c", "import sys; sys.exit(0)"]

        with self.assertRaises(SystemExit) as cm:
            memguard.run_guarded(
                "test_c3",
                cmd,
                override_budget_gib=2.0,
                admit_timeout=0.1,
                poll_seconds=0.05
            )
        self.assertEqual(cm.exception.code, 75)

        # Verify exit code and exact message format via subprocess
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        tools_dir = os.path.join(REPO_ROOT, "tools")
        sub = subprocess.run(
            [
                sys.executable,
                "-I",
                "-c",
                f"import sys; sys.path.insert(0, '{tools_dir}'); import memguard; "
                f"memguard.set_memory_reader(lambda: memguard.MemoryInfo(available_bytes=1073741824, total_bytes=68719476736, pressure_level=1)); "
                f"memguard.run_guarded('test_step_timeout', [sys.executable, '-c', 'sys.exit(0)'], override_budget_gib=2.0, admit_timeout=0.1, poll_seconds=0.05)"
            ],
            capture_output=True,
            text=True,
            env=env
        )
        self.assertEqual(sub.returncode, 75)
        # Expected: need 8.4 GiB (2.0 budget + 6.4 floor), have 1.0 GiB
        expected_msg = (
            "memguard: not enough free memory for test_step_timeout (need 8.4 GiB, have 1.0 GiB) — "
            "other programs are using it; close some or try later"
        )
        self.assertIn(expected_msg, sub.stderr)

    def test_case_4_stops_on_critical_pressure_twice(self):
        """Case 4: Real sleep child is stopped when fake pressure turns critical twice (exit 76)."""
        calls = [0]

        def fake_reader():
            calls[0] += 1
            # Normal pressure during admission check, then critical pressure (4) while running
            p = 1 if calls[0] <= 1 else 4
            return memguard.MemoryInfo(
                available_bytes=20 * (1024**3),
                total_bytes=64 * (1024**3),
                pressure_level=p
            )

        memguard.set_memory_reader(fake_reader)
        cmd = [sys.executable, "-c", "import time; time.sleep(10)"]

        with self.assertRaises(SystemExit) as cm:
            memguard.run_guarded(
                "test_c4",
                cmd,
                override_budget_gib=1.0,
                poll_seconds=0.05,
                stop_grace=1.0
            )
        self.assertEqual(cm.exception.code, 76)

        log_file = memguard.get_log_file()
        with open(log_file, "r", encoding="utf-8") as f:
            records = [json.loads(l) for l in f if l.strip()]
        c4_records = [r for r in records if r["step"] == "test_c4"]
        self.assertTrue(c4_records)
        self.assertEqual(c4_records[-1]["outcome"], "stopped:critical memory pressure")

    def test_case_5_falsifying_runaway_memory(self):
        """Case 5: Falsifying, real memory: child allocating ~200 MiB under 50 MiB budget stopped as runaway."""
        # 50 MiB budget (~0.0488 GiB); cap is 50 * 1.5 = 75 MiB
        budget_gib = 50.0 / 1024.0

        # Child allocates 200 MiB in 20 MiB steps
        child_code = (
            "import time; "
            "chunks = []; "
            "[chunks.append(bytearray(20 * 1024 * 1024)) or time.sleep(0.05) for _ in range(10)]"
        )
        cmd = [sys.executable, "-c", child_code]

        # First run: with runaway check enabled, must exit 76
        with self.assertRaises(SystemExit) as cm:
            memguard.run_guarded(
                "test_c5_runaway",
                cmd,
                override_budget_gib=budget_gib,
                poll_seconds=0.05,
                stop_grace=1.0,
                allow_rss_check=True
            )
        self.assertEqual(cm.exception.code, 76)

        log_file = memguard.get_log_file()
        with open(log_file, "r", encoding="utf-8") as f:
            records = [json.loads(l) for l in f if l.strip()]
        c5_records = [r for r in records if r["step"] == "test_c5_runaway"]
        self.assertTrue(c5_records)
        self.assertEqual(c5_records[-1]["outcome"], "stopped:tree RSS exceeded budget")

        # Falsification check: if RSS check is disabled, the same run completes with exit 0
        code = memguard.run_guarded(
            "test_c5_no_check",
            cmd,
            override_budget_gib=budget_gib,
            poll_seconds=0.05,
            stop_grace=1.0,
            allow_rss_check=False
        )
        self.assertEqual(code, 0)

    def test_case_6_lock_serialization_and_release_on_sigkill(self):
        """Case 6: Second process waits for lock, and lock frees when holder is SIGKILLed."""
        lock_file = memguard.get_lock_file()

        # Process A holds the flock and sleeps
        proc_a_script = (
            f"import fcntl, time; "
            f"f = open('{lock_file}', 'a+'); "
            f"fcntl.flock(f.fileno(), fcntl.LOCK_EX); "
            f"print('LOCKED', flush=True); "
            f"time.sleep(30)"
        )
        proc_a = subprocess.Popen(
            [sys.executable, "-c", proc_a_script],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )

        # Wait until Proc A holds lock
        line = proc_a.stdout.readline().strip()
        self.assertEqual(line, "LOCKED")

        # Process B starts memguard run trying to acquire lock
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        proc_b = subprocess.Popen(
            [
                sys.executable,
                "-I",
                MEMGUARD_PATH,
                "run",
                "godot_selftest",
                "--",
                sys.executable,
                "-c",
                "import sys; sys.exit(0)"
            ],
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )

        # Allow Process B to enter lock wait
        time.sleep(0.5)
        self.assertIsNone(proc_b.poll())

        # SIGKILL Process A
        proc_a.kill()
        proc_a.communicate()

        # Process B should now acquire lock and exit 0
        proc_b.communicate(timeout=5.0)
        self.assertEqual(proc_b.returncode, 0)

    def test_case_7_nested_run_does_not_deadlock(self):
        """Case 7: Nested run with TENTH_SPRING_MEMGUARD_HELD set doesn't deadlock."""
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        env["TENTH_SPRING_MEMGUARD_HELD"] = "outer_step"

        res = subprocess.run(
            [
                sys.executable,
                "-I",
                MEMGUARD_PATH,
                "run",
                "inner_step",
                "--",
                sys.executable,
                "-c",
                "import sys; print('nested ok'); sys.exit(0)"
            ],
            capture_output=True,
            text=True,
            env=env,
            timeout=5.0
        )
        self.assertEqual(res.returncode, 0)
        self.assertIn("nested ok", res.stdout)

    def test_case_8_stopped_when_available_below_floor(self):
        """Case 8: Real sleep child is stopped when available memory drops below FLOOR / 2 (exit 76)."""
        calls = [0]

        def fake_reader():
            calls[0] += 1
            # Normal memory during admission, then drop below floor / 2 while running
            # 64 GiB total -> floor 6.4 GiB -> floor / 2 is 3.2 GiB
            avail = 20 * (1024**3) if calls[0] <= 1 else 2 * (1024**3)
            return memguard.MemoryInfo(
                available_bytes=avail,
                total_bytes=64 * (1024**3),
                pressure_level=1
            )

        memguard.set_memory_reader(fake_reader)
        cmd = [sys.executable, "-c", "import time; time.sleep(10)"]

        with self.assertRaises(SystemExit) as cm:
            memguard.run_guarded(
                "test_c8",
                cmd,
                override_budget_gib=1.0,
                poll_seconds=0.05,
                stop_grace=1.0,
                allow_rss_check=False
            )
        self.assertEqual(cm.exception.code, 76)

        log_file = memguard.get_log_file()
        with open(log_file, "r", encoding="utf-8") as f:
            records = [json.loads(l) for l in f if l.strip()]
        c8_records = [r for r in records if r["step"] == "test_c8"]
        self.assertTrue(c8_records)
        self.assertEqual(c8_records[-1]["outcome"], "stopped:available below floor")

    def test_case_9_waiting_line_printed_when_memory_low(self):
        """Case 9: Waiting line is printed each 30s when memory is insufficient (fake clock near 1.7e9)."""
        import io
        from contextlib import redirect_stderr

        fake_time = [1700000000.0]

        def fake_clock():
            return fake_time[0]

        def fake_sleep(seconds):
            fake_time[0] += seconds

        memguard.set_clock(fake_clock)
        memguard.set_sleep(fake_sleep)

        def fake_reader():
            elapsed = fake_time[0] - 1700000000.0
            if elapsed < 35.0:
                # Need 1.0 GiB budget + 6.4 GiB floor = 7.4 GiB, have 1.0 GiB
                return memguard.MemoryInfo(
                    available_bytes=1 * (1024**3),
                    total_bytes=64 * (1024**3),
                    pressure_level=1
                )
            return memguard.MemoryInfo(
                available_bytes=20 * (1024**3),
                total_bytes=64 * (1024**3),
                pressure_level=1
            )

        memguard.set_memory_reader(fake_reader)
        stderr_buf = io.StringIO()
        cmd = [sys.executable, "-c", "import sys; sys.exit(0)"]
        with redirect_stderr(stderr_buf):
            code = memguard.run_guarded(
                "test_c9",
                cmd,
                override_budget_gib=1.0,
                poll_seconds=2.0
            )
        self.assertEqual(code, 0)
        output = stderr_buf.getvalue()
        self.assertIn("memguard: waiting for memory for test_c9: need 7.4 GiB, have 1.0 GiB", output)

    def test_case_10_measure_is_guarded_and_raise_only(self):
        """Case 10: measure_step is guarded by lock/watchdog and is raise-only unless --replace."""
        import io
        from contextlib import redirect_stdout

        memguard.set_memory_reader(lambda: memguard.MemoryInfo(
            available_bytes=20 * (1024**3),
            total_bytes=64 * (1024**3),
            pressure_level=1
        ))

        budgets_backup = memguard.load_budgets()
        try:
            budgets = memguard.load_budgets()
            budgets["test_c10"] = {
                "budget_gib": 2.0,
                "peak_gib": 1.5,
                "date": "2026-10-10",
                "machine": "test",
                "status": "measured"
            }
            memguard.save_budgets(budgets)

            # 1. Raise-only: trivial command whose peak is ~0 GiB should keep 2.0 GiB budget
            stdout_buf = io.StringIO()
            with redirect_stdout(stdout_buf):
                code = memguard.measure_step("test_c10", [sys.executable, "-c", "import sys; sys.exit(0)"])
            self.assertEqual(code, 0)
            b = memguard.load_budgets()["test_c10"]["budget_gib"]
            self.assertEqual(b, 2.0)
            self.assertIn("kept existing budget", stdout_buf.getvalue())

            # 2. With replace=True, it should overwrite
            stdout_buf = io.StringIO()
            with redirect_stdout(stdout_buf):
                code = memguard.measure_step("test_c10", [sys.executable, "-c", "import sys; sys.exit(0)"], replace=True)
            self.assertEqual(code, 0)
            b2 = memguard.load_budgets()["test_c10"]["budget_gib"]
            self.assertEqual(b2, 0.5)

            # 3. Watchdog: measure_step stops runaway process exceeding 2x cap (exit 76)
            budgets["test_c10_runaway"] = {
                "budget_gib": 0.05,
                "peak_gib": 0.04,
                "date": "2026-10-10",
                "machine": "test",
                "status": "measured"
            }
            memguard.save_budgets(budgets)

            alloc_code = (
                "import time\n"
                "chunks = []\n"
                "for _ in range(10):\n"
                "    chunks.append(b'X' * (20 * 1024 * 1024))\n"
                "    time.sleep(0.05)\n"
                "time.sleep(1.0)\n"
            )
            with self.assertRaises(SystemExit) as cm:
                memguard.measure_step("test_c10_runaway", [sys.executable, "-c", alloc_code])
            self.assertEqual(cm.exception.code, 76)
        finally:
            memguard.save_budgets(budgets_backup)

    def _outcomes(self, step):
        with open(memguard.get_log_file(), "r", encoding="utf-8") as f:
            return [r["outcome"] for r in (json.loads(l) for l in f if l.strip()) if r["step"] == step]

    def test_case_11_parallel_runs_while_the_lock_is_held(self):
        """Case 11: falsifying — a parallel step runs while another process holds the heavy lock; an exclusive one waits."""
        memguard.set_memory_reader(lambda: memguard.MemoryInfo(
            available_bytes=20 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1))
        lock_file = memguard.get_lock_file()
        holder = subprocess.Popen(
            [sys.executable, "-c",
             f"import fcntl, time; f = open({lock_file!r}, 'a+'); fcntl.flock(f.fileno(), fcntl.LOCK_EX); "
             f"print('LOCKED', flush=True); time.sleep(30)"],
            stdout=subprocess.PIPE, text=True)
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        ok = [sys.executable, "-c", "import sys; sys.exit(0)"]
        try:
            self.assertEqual(holder.stdout.readline().strip(), "LOCKED")
            t0 = time.time()
            self.assertEqual(memguard.run_guarded("test_c11_parallel", ok, override_budget_gib=1.0, parallel=True,
                                                  poll_seconds=0.05), 0)
            self.assertLess(time.time() - t0, 5.0)
            exclusive = subprocess.Popen([sys.executable, "-I", MEMGUARD_PATH, "run", "godot_selftest", "--", *ok],
                                         env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            time.sleep(0.5)
            self.assertIsNone(exclusive.poll())  # still waiting for the lock
        finally:
            holder.kill()
            holder.communicate()
        exclusive.communicate(timeout=10.0)
        self.assertEqual(exclusive.returncode, 0)

    def test_case_12_parallel_admission_leaves_room_for_running_steps(self):
        """Case 12: a parallel step waits while the running steps may still grow into the memory it would take."""
        memguard.set_memory_reader(lambda: memguard.MemoryInfo(
            available_bytes=20 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1))
        ok = [sys.executable, "-c", "import sys; sys.exit(0)"]
        sleeper = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"])
        try:
            # Another guarded step is running with a 20 GiB budget, and its tree uses almost nothing yet
            memguard._ledger_edit(lambda entries: entries.append(
                {"id": "other", "pid": sleeper.pid, "step": "other_step", "budget_gib": 20.0, "mode": "exclusive",
                 "started": "2026-11-01T00:00:00+00:00"}))
            # 1 GiB + 6.4 GiB floor fits in 20 GiB, but not with the other step's ~20 GiB still to come
            with self.assertRaises(SystemExit) as cm:
                memguard.run_guarded("test_c12_parallel", ok, override_budget_gib=1.0, parallel=True,
                                     admit_timeout=0.2, poll_seconds=0.05)
            self.assertEqual(cm.exception.code, 75)
            # An exclusive step's admission is unchanged: budget + FLOOR only
            self.assertEqual(memguard.run_guarded("test_c12_exclusive", ok, override_budget_gib=1.0,
                                                  poll_seconds=0.05), 0)
        finally:
            sleeper.kill()
            sleeper.communicate()
        # Once that step's process is gone, its entry is dropped and the parallel step is admitted
        self.assertEqual(memguard.run_guarded("test_c12_parallel", ok, override_budget_gib=1.0, parallel=True,
                                              admit_timeout=0.2, poll_seconds=0.05), 0)
        self.assertEqual(memguard.running_steps(), [])

    def test_case_13_parallel_step_yields_first(self):
        """Case 13: falsifying — a parallel step stops below FLOOR and on one critical poll; an exclusive one runs on."""
        long_cmd = [sys.executable, "-c", "import time; time.sleep(10)"]
        short_cmd = [sys.executable, "-c", "import time; time.sleep(0.5)"]

        def reader_from(watch_reading):
            calls = [0]

            def reader():
                calls[0] += 1
                if calls[0] <= 1:  # admission
                    return memguard.MemoryInfo(available_bytes=20 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1)
                return watch_reading(calls[0])
            return reader

        # 64 GiB total -> floor 6.4 GiB; 5 GiB is under the floor but above half of it
        below_floor = lambda n: memguard.MemoryInfo(available_bytes=5 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1)
        # one critical poll, then normal again
        critical_once = lambda n: memguard.MemoryInfo(available_bytes=20 * (1024**3), total_bytes=64 * (1024**3),
                                                      pressure_level=4 if n == 2 else 1)
        for name, reading, cause in (("floor", below_floor, "available below floor"),
                                     ("pressure", critical_once, "critical memory pressure")):
            memguard.set_memory_reader(reader_from(reading))
            with self.assertRaises(SystemExit) as cm:
                memguard.run_guarded(f"test_c13_parallel_{name}", long_cmd, override_budget_gib=1.0, parallel=True,
                                     poll_seconds=0.05, stop_grace=1.0, allow_rss_check=False)
            self.assertEqual(cm.exception.code, 76)
            self.assertEqual(self._outcomes(f"test_c13_parallel_{name}")[-1], f"stopped:yielded: {cause}")
            memguard.set_memory_reader(reader_from(reading))
            self.assertEqual(memguard.run_guarded(f"test_c13_exclusive_{name}", short_cmd, override_budget_gib=1.0,
                                                  poll_seconds=0.05, stop_grace=1.0, allow_rss_check=False), 0)
        self.assertEqual(memguard.running_steps(), [])

    def test_case_14_running_steps_are_listed_with_their_mode(self):
        """Case 14: a running step is in the ledger with its mode, and leaves it when it ends (CLI flags)."""
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        ledger = memguard.get_ledger_file()
        show = [sys.executable, "-c", f"import json; print(json.dumps(json.load(open({ledger!r}))))"]
        res = subprocess.run([sys.executable, "-I", MEMGUARD_PATH, "run", "--parallel", "--admit-timeout", "0",
                              "godot_selftest", "--", *show], env=env, capture_output=True, text=True, timeout=30.0)
        self.assertEqual(res.returncode, 0, res.stderr)
        entries = json.loads(res.stdout.strip().splitlines()[-1])
        self.assertEqual([(e["step"], e["mode"]) for e in entries], [("godot_selftest", "parallel")])
        self.assertEqual(memguard.running_steps(), [])
        bad = subprocess.run([sys.executable, "-I", MEMGUARD_PATH, "run", "--admit-timeout", "soon", "godot_selftest",
                              "--", *show], env=env, capture_output=True, text=True, timeout=30.0)
        self.assertEqual(bad.returncode, 1)

    def test_case_15_admit_timeout_zero_waits_without_limit(self):
        """Case 15: falsifying — admit_timeout 0 keeps waiting past 15 minutes, then runs when memory frees."""
        fake_time = [1700000000.0]
        memguard.set_clock(lambda: fake_time[0])
        memguard.set_sleep(lambda s: fake_time.__setitem__(0, fake_time[0] + s))

        def reader():
            short = fake_time[0] - 1700000000.0 < 20 * 60.0
            return memguard.MemoryInfo(available_bytes=(1 if short else 20) * (1024**3), total_bytes=64 * (1024**3),
                                       pressure_level=1)
        memguard.set_memory_reader(reader)
        import io
        from contextlib import redirect_stderr
        with redirect_stderr(io.StringIO()):
            code = memguard.run_guarded("test_c15", [sys.executable, "-c", "import sys; sys.exit(0)"],
                                        override_budget_gib=1.0, admit_timeout=0, poll_seconds=2.0, parallel=True)
        self.assertEqual(code, 0)

    def test_case_16_stopping_the_guard_stops_its_child(self):
        """Case 16: falsifying — SIGTERM or Ctrl-C to the guard also stops its child (exit 130), which runs in its
        own session and would otherwise keep running unwatched."""
        env = os.environ.copy()
        env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        pid_file = os.path.join(self.test_dir, "child.pid")
        child = [sys.executable, "-c",
                 f"import os, time; open({pid_file!r}, 'w').write(str(os.getpid())); time.sleep(60)"]
        tools_dir = os.path.dirname(MEMGUARD_PATH)
        wrapper = (
            f"import sys; sys.path.insert(0, {tools_dir!r}); import memguard; "
            "memguard.set_memory_reader(lambda: memguard.MemoryInfo("
            "available_bytes=48 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1)); "
            "memguard.main()"
        )
        for sig in (signal.SIGTERM, signal.SIGINT):
            if os.path.exists(pid_file):
                os.remove(pid_file)
            guard = subprocess.Popen([sys.executable, "-I", "-c", wrapper, "run", "--parallel", "godot_selftest", "--",
                                      *child], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            deadline = time.time() + 20.0
            while not (os.path.exists(pid_file) and open(pid_file).read()):
                self.assertLess(time.time(), deadline, "the child never started")
                time.sleep(0.05)
            child_pid = int(open(pid_file).read())
            try:
                guard.send_signal(sig)
                guard.wait(timeout=20.0)
                self.assertEqual(guard.returncode, 130)
                gone = False
                for _ in range(50):
                    try:
                        os.kill(child_pid, 0)
                    except ProcessLookupError:
                        gone = True
                        break
                    time.sleep(0.1)
                self.assertTrue(gone, "the child outlived its guard")
            finally:
                try:
                    os.kill(child_pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
        self.assertEqual(memguard.running_steps(), [])

    def test_case_17_samples_memory_at_two_tenths_second(self):
        """Case 17: falsifying — memguard samples a step's memory at 0.2 s (F49), capturing short step peaks."""
        child_code = (
            "import time; "
            "blob = bytearray(64 * 1024 * 1024); "
            "time.sleep(0.6)"
        )
        cmd = [sys.executable, "-c", child_code]
        code = memguard.run_guarded("test_c17", cmd, override_budget_gib=1.0)
        self.assertEqual(code, 0)

        log_file = memguard.get_log_file()
        with open(log_file, "r", encoding="utf-8") as f:
            records = [json.loads(l) for l in f if l.strip()]
        c17_records = [r for r in records if r["step"] == "test_c17"]
        self.assertTrue(c17_records)
        self.assertGreaterEqual(c17_records[-1]["peak"], 0.05)

    def test_case_18_refuses_direct_godot_without_wrapper_env(self):
        """Case 18 (Item 121 / F133): memguard refuses a Godot executable unless TENTH_SPRING_GODOT_VIA_WRAPPER=1,
        including when TENTH_SPRING_MEMGUARD_HELD is set and in measure_step, while allowing wrapped launches and
        normal Python scripts (including godot.py)."""
        import io
        from contextlib import redirect_stderr

        fake_app_dir = os.path.join(self.test_dir, "Godot.app", "Contents", "MacOS")
        os.makedirs(fake_app_dir, exist_ok=True)
        fake_godot = os.path.join(fake_app_dir, "Godot")
        with open(fake_godot, "w", encoding="utf-8") as fh:
            fh.write("#!/bin/sh\necho RAN_FAKE_GODOT\nexit 0\n")
        os.chmod(fake_godot, 0o755)

        fake_godot4 = os.path.join(self.test_dir, "godot4")
        with open(fake_godot4, "w", encoding="utf-8") as fh:
            fh.write("#!/bin/sh\necho RAN_FAKE_GODOT4\nexit 0\n")
        os.chmod(fake_godot4, 0o755)

        fake_godot_py = os.path.join(self.test_dir, "godot.py")
        with open(fake_godot_py, "w", encoding="utf-8") as fh:
            fh.write(f"#!{sys.executable}\nprint('RAN_PY_WRAPPER')\n")
        os.chmod(fake_godot_py, 0o755)

        base_env = os.environ.copy()
        base_env["TENTH_SPRING_LOCK_DIR"] = self.lock_dir
        base_env.pop("TENTH_SPRING_MEMGUARD_HELD", None)
        base_env.pop("TENTH_SPRING_GODOT_VIA_WRAPPER", None)

        # 1. Direct CLI `memguard.py run` with macOS-style fake Godot binary -> refused (exit 2, constraint 7, never spawned)
        res_refused = subprocess.run(
            [sys.executable, "-I", MEMGUARD_PATH, "run", "godot_tests", "--", fake_godot, "--version"],
            env=base_env,
            capture_output=True,
            text=True,
            timeout=10.0,
        )
        self.assertEqual(res_refused.returncode, 2, f"expected exit 2, got {res_refused.returncode}: {res_refused.stderr}")
        self.assertIn("standing constraint 7", res_refused.stderr.lower())
        self.assertIn("tools/godot.py", res_refused.stderr)
        self.assertNotIn("RAN_FAKE_GODOT", res_refused.stdout)

        # 2. Linux-style fake `godot4` binary -> also refused (exit 2)
        res_refused4 = subprocess.run(
            [sys.executable, "-I", MEMGUARD_PATH, "run", "godot_tests", "--", fake_godot4, "--version"],
            env=base_env,
            capture_output=True,
            text=True,
            timeout=10.0,
        )
        self.assertEqual(res_refused4.returncode, 2)
        self.assertIn("standing constraint 7", res_refused4.stderr.lower())
        self.assertNotIn("RAN_FAKE_GODOT4", res_refused4.stdout)

        # 3. Nested TENTH_SPRING_MEMGUARD_HELD must NOT bypass the direct-Godot refusal
        nested_env = base_env.copy()
        nested_env["TENTH_SPRING_MEMGUARD_HELD"] = "outer_step"
        res_nested = subprocess.run(
            [sys.executable, "-I", MEMGUARD_PATH, "run", "godot_tests", "--", fake_godot],
            env=nested_env,
            capture_output=True,
            text=True,
            timeout=10.0,
        )
        self.assertEqual(res_nested.returncode, 2)
        self.assertIn("standing constraint 7", res_nested.stderr.lower())
        self.assertNotIn("RAN_FAKE_GODOT", res_nested.stdout)

        # 4. measure_step also refuses unwrapped Godot executable (exit 2)
        err_buf = io.StringIO()
        with redirect_stderr(err_buf):
            rc_measure = memguard.measure_step("godot_tests", [fake_godot])
        self.assertEqual(rc_measure, 2)
        self.assertIn("standing constraint 7", err_buf.getvalue().lower())

        # 5. Wrapped CLI launch with TENTH_SPRING_GODOT_VIA_WRAPPER=1 -> allowed (exit 0)
        tools_dir = os.path.dirname(MEMGUARD_PATH)
        wrapper = (
            f"import sys; sys.path.insert(0, {tools_dir!r}); import memguard; "
            "memguard.set_memory_reader(lambda: memguard.MemoryInfo("
            "available_bytes=48 * (1024**3), total_bytes=64 * (1024**3), pressure_level=1)); "
            "sys.exit(memguard.main())"
        )
        allowed_env = base_env.copy()
        allowed_env["TENTH_SPRING_GODOT_VIA_WRAPPER"] = "1"
        res_allowed = subprocess.run(
            [sys.executable, "-I", "-c", wrapper, "run", "godot_selftest", "--", fake_godot],
            env=allowed_env,
            capture_output=True,
            text=True,
            timeout=15.0,
        )
        self.assertEqual(res_allowed.returncode, 0, res_allowed.stderr)
        self.assertIn("RAN_FAKE_GODOT", res_allowed.stdout)

        # 6. Normal Python scripts (including a script named godot.py) remain allowed WITHOUT wrapper env var
        res_py = subprocess.run(
            [sys.executable, "-I", "-c", wrapper, "run", "godot_selftest", "--", sys.executable, fake_godot_py],
            env=base_env,
            capture_output=True,
            text=True,
            timeout=15.0,
        )
        self.assertEqual(res_py.returncode, 0, res_py.stderr)
        self.assertIn("RAN_PY_WRAPPER", res_py.stdout)

        # 7. Helper classifier checks
        self.assertTrue(hasattr(memguard, "_is_godot_executable"))
        for yes_prog in (
            "/Applications/Godot.app/Contents/MacOS/Godot",
            fake_godot,
            "godot",
            "godot4",
            "/usr/local/bin/Godot_v4.3-stable_linux.x86_64",
            r"C:\Godot\godot.exe",
        ):
            self.assertTrue(memguard._is_godot_executable(yes_prog), f"expected True for {yes_prog!r}")
        for no_prog in (sys.executable, "python3", "tools/godot.py", fake_godot_py, ""):
            self.assertFalse(memguard._is_godot_executable(no_prog), f"expected False for {no_prog!r}")


if __name__ == "__main__":
    unittest.main()

