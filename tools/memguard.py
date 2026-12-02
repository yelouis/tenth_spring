#!/usr/bin/env python3
"""
Tenth Spring — Developer Tooling Memory Guard (tools/memguard.py)
Contract: docs/design_memory_and_resources.md §1, §2, §4

Admits, serializes, and watches heavy developer commands (Godot, Flutter, spikes).
Pure Python 3 standard library; runs under python3 -I.
"""

import datetime
import fcntl
import importlib.util
import json
import math
import os
import platform
import re
import signal
import subprocess
import sys
import time

# --- Constants (design_memory_and_resources.md §2) ---
FLOOR_MIN_BYTES = 4 * 1024 * 1024 * 1024  # 4 GiB
FLOOR_RATIO = 0.10  # 10% of total RAM
FLOOR_MAX_RATIO = 0.25  # at most 25% of total RAM on memory-constrained machines (< 16 GiB)
POLL_SECONDS = 2.0
ADMIT_TIMEOUT = 15 * 60.0  # 15 minutes
STOP_GRACE = 10.0  # 10 seconds (SIGTERM -> SIGKILL)
RUNAWAY_FACTOR = 1.5
BUDGET_MARGIN = 1.25
DEFAULT_UNMEASURED_BUDGET_GIB = 8.0

EXIT_GODOT_DIRECT_REFUSED = 2
EXIT_ADMIT_TIMEOUT = 75
EXIT_STOPPED_BY_GUARD = 76

ENV_MEMGUARD_HELD = "TENTH_SPRING_MEMGUARD_HELD"
ENV_LOCK_DIR = "TENTH_SPRING_LOCK_DIR"
ENV_LOG_DIR = "TENTH_SPRING_LOG_DIR"
ENV_GODOT_VIA_WRAPPER = "TENTH_SPRING_GODOT_VIA_WRAPPER"
REFUSE_DIRECT_GODOT_MSG = (
    "memguard: refusing direct Godot launch (standing constraint 7, F133) — "
    "launch Godot only through tools/godot.py (or game/tests/test_runner.py)."
)
_GODOT_BASENAME_RE = re.compile(r"^godot(?:[._-].*|[0-9]+(?:\.[0-9]+)*)?(?:\.exe)?$")
_godot_bin_env_key_cache: str | None = None

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUDGETS_FILE = os.path.join(REPO_ROOT, "tools", "memguard_budgets.json")


def _get_godot_bin_env_key() -> str:
    global _godot_bin_env_key_cache
    if _godot_bin_env_key_cache is not None:
        return _godot_bin_env_key_cache
    key = ""
    godot_py = os.path.join(REPO_ROOT, "tools", "godot.py")
    if os.path.isfile(godot_py):
        try:
            spec = importlib.util.spec_from_file_location("_tenth_spring_godot_wrapper", godot_py)
            if spec is not None and spec.loader is not None:
                mod = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(mod)
                val = getattr(mod, "BIN_ENV_KEY", "")
                if isinstance(val, str):
                    key = val
        except Exception:
            key = ""
    _godot_bin_env_key_cache = key
    return key


def _is_godot_executable(prog: str) -> bool:
    raw = (prog or "").strip()
    if not raw:
        return False
    norm_slash = raw.replace("\\", "/")
    base = norm_slash.rstrip("/").rsplit("/", 1)[-1]
    base_lower = base.lower()
    if base_lower.endswith((".py", ".pyc")):
        return False
    if _GODOT_BASENAME_RE.fullmatch(base_lower):
        return True
    if "/godot.app/contents/macos/" in norm_slash.lower():
        return True
    bin_key = _get_godot_bin_env_key()
    configured = os.environ.get(bin_key, "").strip() if bin_key else ""
    if configured:
        if os.path.normpath(raw) == os.path.normpath(configured):
            return True
        try:
            if os.path.realpath(raw) == os.path.realpath(configured):
                return True
        except OSError:
            pass
    if os.path.exists(raw):
        try:
            real_slash = os.path.realpath(raw).replace("\\", "/")
            real_base = real_slash.rstrip("/").rsplit("/", 1)[-1].lower()
            if not real_base.endswith((".py", ".pyc")) and (
                _GODOT_BASENAME_RE.fullmatch(real_base)
                or "/godot.app/contents/macos/" in real_slash.lower()
            ):
                return True
        except OSError:
            pass
    return False


def _refuse_direct_godot(cmd: list[str]) -> bool:
    if cmd and _is_godot_executable(cmd[0]) and os.environ.get(ENV_GODOT_VIA_WRAPPER) != "1":
        print(REFUSE_DIRECT_GODOT_MSG, file=sys.stderr)
        return True
    return False

# --- Injections for testing ---
_reader_override = None
_clock_override = None
_sleep_override = None


class MemoryInfo:
    def __init__(self, available_bytes=None, total_bytes=None, pressure_level=None):
        self.available_bytes = available_bytes
        self.total_bytes = total_bytes
        self.pressure_level = pressure_level

    def __repr__(self):
        return (
            f"MemoryInfo(avail={self.available_bytes}, total={self.total_bytes}, "
            f"pressure={self.pressure_level})"
        )


def set_memory_reader(fn):
    global _reader_override
    _reader_override = fn


def set_clock(fn):
    global _clock_override
    _clock_override = fn


def set_sleep(fn):
    global _sleep_override
    _sleep_override = fn


def reset_injections():
    global _reader_override, _clock_override, _sleep_override
    _reader_override = None
    _clock_override = None
    _sleep_override = None


def now() -> float:
    if _clock_override is not None:
        return _clock_override()
    return time.time()


def sleep(seconds: float) -> None:
    if _sleep_override is not None:
        _sleep_override(seconds)
    else:
        time.sleep(seconds)


def get_floor_bytes(total_bytes: int | None) -> int:
    if total_bytes is not None and total_bytes > 0:
        base_floor = min(FLOOR_MIN_BYTES, int(total_bytes * FLOOR_MAX_RATIO))
        return max(base_floor, int(total_bytes * FLOOR_RATIO))
    return FLOOR_MIN_BYTES



def _read_macos_memory() -> MemoryInfo:
    total_bytes = None
    try:
        res = subprocess.run(["sysctl", "-n", "hw.memsize"], capture_output=True, text=True, check=False)
        if res.returncode == 0 and res.stdout.strip():
            total_bytes = int(res.stdout.strip())
    except Exception:
        pass

    pressure_level = 1
    try:
        res = subprocess.run(["sysctl", "-n", "kern.memorystatus_vm_pressure_level"], capture_output=True, text=True, check=False)
        if res.returncode == 0 and res.stdout.strip():
            pressure_level = int(res.stdout.strip())
    except Exception:
        pass

    available_bytes = None
    try:
        res = subprocess.run(["vm_stat"], capture_output=True, text=True, check=False)
        if res.returncode == 0 and res.stdout:
            out = res.stdout
            pg_match = re.search(r"page size of (\d+) bytes", out)
            page_size = int(pg_match.group(1)) if pg_match else 4096

            stats = {}
            for line in out.splitlines():
                m = re.match(r"^\"?([^\":]+)\"?:?\s+(\d+)\.", line.strip())
                if m:
                    stats[m.group(1)] = int(m.group(2))

            free = stats.get("Pages free", 0)
            inactive = stats.get("Pages inactive", 0)
            speculative = stats.get("Pages speculative", 0)
            purgeable = stats.get("Pages purgeable", 0)
            available_bytes = (free + inactive + speculative + purgeable) * page_size
    except Exception:
        pass

    return MemoryInfo(available_bytes=available_bytes, total_bytes=total_bytes, pressure_level=pressure_level)


def _read_linux_memory() -> MemoryInfo:
    total_bytes = None
    available_bytes = None
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                parts = line.split()
                if len(parts) >= 2:
                    key = parts[0].rstrip(":")
                    val_kb = int(parts[1])
                    if key == "MemTotal":
                        total_bytes = val_kb * 1024
                    elif key == "MemAvailable":
                        available_bytes = val_kb * 1024
    except Exception:
        pass

    pressure_level = 1
    if available_bytes is not None and total_bytes is not None:
        floor = get_floor_bytes(total_bytes)
        pressure_level = 4 if available_bytes < floor else 1

    return MemoryInfo(available_bytes=available_bytes, total_bytes=total_bytes, pressure_level=pressure_level)


_unreadable_warned = False


def read_memory() -> MemoryInfo:
    global _unreadable_warned
    if _reader_override is not None:
        return _reader_override()

    plat = sys.platform
    if plat == "darwin":
        return _read_macos_memory()
    elif plat.startswith("linux"):
        return _read_linux_memory()
    else:
        if not _unreadable_warned:
            print(f"memguard: memory unreadable on {plat} — lock only", file=sys.stderr)
            _unreadable_warned = True
        return MemoryInfo(available_bytes=None, total_bytes=None, pressure_level=None)


def get_process_tree_rss(root_pid: int) -> int:
    try:
        res = subprocess.run(
            ["ps", "-A", "-o", "pid=,ppid=,rss="],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False
        )
    except Exception:
        return 0

    if res.returncode != 0 or not res.stdout:
        return 0

    tree = {}
    for line in res.stdout.splitlines():
        parts = line.strip().split()
        if len(parts) >= 3:
            try:
                pid = int(parts[0])
                ppid = int(parts[1])
                rss_kb = int(parts[2])
                tree[pid] = (ppid, rss_kb)
            except ValueError:
                continue

    if root_pid not in tree:
        return 0

    descendants = {root_pid}
    added = True
    while added:
        added = False
        for pid, (ppid, _) in tree.items():
            if ppid in descendants and pid not in descendants:
                descendants.add(pid)
                added = True

    total_rss_bytes = sum(tree[pid][1] * 1024 for pid in descendants if pid in tree)
    return total_rss_bytes


def get_lock_dir() -> str:
    override = os.environ.get(ENV_LOCK_DIR)
    if override:
        return override
    return os.path.expanduser("~/.cache/tenth_spring/locks")


def get_lock_file() -> str:
    return os.path.join(get_lock_dir(), "heavy.lock")


def get_log_file() -> str:
    if os.environ.get(ENV_LOG_DIR):
        return os.path.join(os.environ[ENV_LOG_DIR], "memguard.log")
    if os.environ.get(ENV_LOCK_DIR):
        return os.path.join(os.path.dirname(get_lock_dir()), "memguard.log")
    return os.path.expanduser("~/.cache/tenth_spring/memguard.log")


def get_ledger_file() -> str:
    return os.path.join(get_lock_dir(), "running.json")


def get_ledger_lock_file() -> str:
    return os.path.join(get_lock_dir(), "ledger.lock")


def _pid_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except (OSError, ValueError, OverflowError):
        return False
    return True


def _ledger_edit(edit):
    """Runs edit(entries) under the short ledger lock, on the entries whose memguard process is still alive.
    Whatever edit leaves in the list is saved; its return value is returned."""
    lock_path = get_ledger_lock_file()
    os.makedirs(os.path.dirname(lock_path), exist_ok=True)
    with open(lock_path, "a+") as fd:
        fcntl.flock(fd.fileno(), fcntl.LOCK_EX)
        try:
            path = get_ledger_file()
            try:
                with open(path, "r", encoding="utf-8") as f:
                    entries = json.load(f)
            except (OSError, ValueError):
                entries = []
            if not isinstance(entries, list):
                entries = []
            entries[:] = [e for e in entries if isinstance(e, dict) and _pid_alive(int(e.get("pid", -1)))]
            result = edit(entries)
            tmp = path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(entries, f, indent=1)
                f.write("\n")
            os.replace(tmp, path)
            return result
        finally:
            fcntl.flock(fd.fileno(), fcntl.LOCK_UN)


def running_steps() -> list:
    """The guarded steps running now, from the ledger."""
    return _ledger_edit(lambda entries: [dict(e) for e in entries])


def _headroom_bytes(entries: list) -> int:
    """Memory the running steps may still grow into: each one's budget minus its process tree's RSS now."""
    total = 0
    for e in entries:
        budget_bytes = int(float(e.get("budget_gib", 0.0)) * (1024**3))
        total += max(0, budget_bytes - get_process_tree_rss(int(e["pid"])))
    return total


def _try_admit(step: str, budget_gib: float, parallel: bool, mem: MemoryInfo):
    """Decides admission under the ledger lock and, when admitted, records the step there.
    Returns (entry id or None, bytes required). An exclusive step needs budget + FLOOR, as always; a parallel
    step also leaves room for what the other running steps may still grow into."""
    def edit(entries):
        required = None
        if mem.available_bytes is not None:
            required = int(budget_gib * (1024**3)) + get_floor_bytes(mem.total_bytes)
            if parallel:
                required += _headroom_bytes(entries)
            if mem.available_bytes < required or (mem.pressure_level is not None and mem.pressure_level >= 4):
                return None, required
        entry_id = f"{os.getpid()}-{os.urandom(4).hex()}"
        entries.append({"id": entry_id, "pid": os.getpid(), "step": step, "budget_gib": round(budget_gib, 3),
                        "mode": "parallel" if parallel else "exclusive",
                        "started": datetime.datetime.now(datetime.timezone.utc).isoformat()})
        return entry_id, required
    return _ledger_edit(edit)


def _deregister(entry_id: str | None):
    if entry_id is None:
        return
    try:
        _ledger_edit(lambda entries: entries.__setitem__(slice(None), [e for e in entries if e.get("id") != entry_id]))
    except Exception as e:
        print(f"memguard: failed to update the ledger {get_ledger_file()}: {e}", file=sys.stderr)


def _log_run(step: str, budget: float, peak: float, waited_ms: int, outcome: str):
    log_path = get_log_file()
    try:
        os.makedirs(os.path.dirname(log_path), exist_ok=True)
        record = {
            "step": step,
            "budget": round(budget, 3),
            "peak": round(peak, 3),
            "waited_ms": waited_ms,
            "outcome": outcome,
            "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat()
        }
        with open(log_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(record) + "\n")
    except Exception as e:
        print(f"memguard: failed to append to log {log_path}: {e}", file=sys.stderr)


def load_budgets() -> dict:
    if os.path.isfile(BUDGETS_FILE):
        try:
            with open(BUDGETS_FILE, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception as e:
            print(f"memguard: failed reading {BUDGETS_FILE}: {e}", file=sys.stderr)
    return {}


def save_budgets(budgets: dict):
    try:
        os.makedirs(os.path.dirname(BUDGETS_FILE), exist_ok=True)
        with open(BUDGETS_FILE, "w", encoding="utf-8") as f:
            json.dump(budgets, f, indent=2)
            f.write("\n")
    except Exception as e:
        print(f"memguard: failed writing {BUDGETS_FILE}: {e}", file=sys.stderr)


def get_step_budget(step: str) -> tuple[float, bool]:
    budgets = load_budgets()
    entry = budgets.get(step)
    if entry is not None:
        if isinstance(entry, dict):
            b = float(entry.get("budget_gib", DEFAULT_UNMEASURED_BUDGET_GIB))
            is_unmeasured = entry.get("status") == "UNMEASURED"
            return b, is_unmeasured
        elif isinstance(entry, (int, float)):
            return float(entry), False
    return DEFAULT_UNMEASURED_BUDGET_GIB, True


class _Interrupted(Exception):
    """SIGTERM reached the guard itself."""


def _raise_interrupted(signum, frame):
    raise _Interrupted()


def _stop_group(proc, stop_grace: float):
    """Stops the child's whole process group: SIGTERM, then SIGKILL after stop_grace."""
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    grace_start = now()
    while now() - grace_start < stop_grace:
        if proc.poll() is not None:
            break
        sleep(0.2)
    if proc.poll() is None:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=5.0)
        except Exception:
            pass


def run_guarded(
    step: str,
    cmd: list[str],
    admit_timeout: float = ADMIT_TIMEOUT,
    poll_seconds: float = POLL_SECONDS,
    stop_grace: float = STOP_GRACE,
    runaway_factor: float = RUNAWAY_FACTOR,
    override_budget_gib: float | None = None,
    allow_rss_check: bool = True,
    parallel: bool = False
) -> int:
    """Executes cmd guarded by admission, machine-wide serialization, and watchdog.

    parallel=True (`memguard run --parallel`) is for a long job that shares no state with this project's other
    steps, such as the local image model's server: it skips the exclusive lock, so it runs alongside other steps
    when memory allows, and it yields first — its watchdog stops it at FLOOR and on one critical poll, before
    any other step's guard would act. It never signals a process outside its own group.
    admit_timeout 0 waits for memory without a limit."""
    if _refuse_direct_godot(cmd):
        return EXIT_GODOT_DIRECT_REFUSED

    # Nested run bypass
    if os.environ.get(ENV_MEMGUARD_HELD):
        res = subprocess.run(cmd)
        return res.returncode

    if override_budget_gib is not None:
        budget_gib = override_budget_gib
        is_unmeasured = False
    else:
        budget_gib, is_unmeasured = get_step_budget(step)

    if is_unmeasured:
        print(f"memguard: WARNING: step '{step}' is UNMEASURED — using {budget_gib:.1f} GiB default budget", file=sys.stderr)

    wait_start = now()
    lock_fd = None
    entry_id = None

    try:
        # 1. Acquire machine-wide exclusive lock (a parallel step doesn't)
        if not parallel:
            lock_file = get_lock_file()
            os.makedirs(os.path.dirname(lock_file), exist_ok=True)
            lock_fd = open(lock_file, "a+")
            fcntl.flock(lock_fd.fileno(), fcntl.LOCK_EX)
            try:
                lock_fd.seek(0)
                lock_fd.truncate()
                lock_fd.write(f"{os.getpid()}\n")
                lock_fd.flush()
            except Exception:
                pass

        # 2. Wait for room (admission); an admitted step is recorded in the ledger
        last_logged_elapsed = 0.0
        while True:
            mem = read_memory()
            entry_id, required_bytes = _try_admit(step, budget_gib, parallel, mem)
            if entry_id is not None:
                # Room admitted (or the platform is unreadable: serialize with the lock only)
                break

            elapsed = now() - wait_start
            if admit_timeout and elapsed >= admit_timeout:
                need_gib = required_bytes / (1024**3)
                have_gib = mem.available_bytes / (1024**3)
                msg = (
                    f"memguard: not enough free memory for {step} "
                    f"(need {need_gib:.1f} GiB, have {have_gib:.1f} GiB) — "
                    f"other programs are using it; close some or try later"
                )
                print(msg, file=sys.stderr)
                _log_run(step, budget_gib, 0.0, int(elapsed * 1000), "timeout")
                sys.exit(EXIT_ADMIT_TIMEOUT)

            if elapsed - last_logged_elapsed >= 30.0:
                last_logged_elapsed = elapsed
                need_gib = required_bytes / (1024**3)
                have_gib = mem.available_bytes / (1024**3)
                print(
                    f"memguard: waiting for memory for {step}: need {need_gib:.1f} GiB, have {have_gib:.1f} GiB",
                    file=sys.stderr
                )

            sleep(poll_seconds)

        waited_ms = int((now() - wait_start) * 1000)

        # 3. Launch child in own process group and run watchdog
        child_env = os.environ.copy()
        child_env[ENV_MEMGUARD_HELD] = step

        proc = subprocess.Popen(cmd, start_new_session=True, env=child_env)
        # Ctrl-C or SIGTERM to the guard stops its child too: the child runs in its own session, so it would
        # otherwise keep running unwatched
        try:
            previous_term = signal.signal(signal.SIGTERM, _raise_interrupted)
        except ValueError:  # not the main thread
            previous_term = None
        peak_rss = 0
        try:
            critical_pressure_count = 0
            budget_bytes = int(budget_gib * (1024**3))

            interval = min(0.2, poll_seconds)
            while proc.poll() is None:
                sleep(interval)
                interval = poll_seconds

                current_rss = get_process_tree_rss(proc.pid)
                if current_rss > peak_rss:
                    peak_rss = current_rss

                mem = read_memory()
                cause = None

                # A parallel step yields first: one critical poll, or available below FLOOR (not FLOOR / 2)
                if mem.pressure_level is not None and mem.pressure_level >= 4:
                    critical_pressure_count += 1
                    if critical_pressure_count >= (1 if parallel else 2):
                        cause = "critical memory pressure"
                else:
                    critical_pressure_count = 0

                if not cause and mem.available_bytes is not None:
                    floor_bytes = get_floor_bytes(mem.total_bytes)
                    if mem.available_bytes < (floor_bytes if parallel else floor_bytes / 2):
                        cause = "available below floor"

                if not cause and allow_rss_check:
                    if current_rss > budget_bytes * runaway_factor:
                        cause = "tree RSS exceeded budget"

                if cause and parallel:
                    cause = f"yielded: {cause}"

                if cause:
                    _stop_group(proc, stop_grace)

                    peak_gib = peak_rss / (1024**3)
                    print(f"memguard: stopped {step} — {cause}; peak {peak_gib:.1f} GiB", file=sys.stderr)
                    _log_run(step, budget_gib, peak_gib, waited_ms, f"stopped:{cause}")
                    sys.exit(EXIT_STOPPED_BY_GUARD)

            proc.wait()
            peak_gib = peak_rss / (1024**3)
            outcome = "ok" if proc.returncode == 0 else f"failed:{proc.returncode}"
            _log_run(step, budget_gib, peak_gib, waited_ms, outcome)

            return proc.returncode
        except (KeyboardInterrupt, _Interrupted):
            _stop_group(proc, stop_grace)
            peak_gib = peak_rss / (1024**3)
            print(f"memguard: stopped {step} — interrupted; peak {peak_gib:.1f} GiB", file=sys.stderr)
            _log_run(step, budget_gib, peak_gib, waited_ms, "interrupted")
            sys.exit(130)
        finally:
            if previous_term is not None:
                signal.signal(signal.SIGTERM, previous_term)
    finally:
        _deregister(entry_id)
        if lock_fd is not None:
            try:
                fcntl.flock(lock_fd.fileno(), fcntl.LOCK_UN)
            except Exception:
                pass
            try:
                lock_fd.close()
            except Exception:
                pass


def measure_step(
    step: str,
    cmd: list[str],
    replace: bool = False,
    admit_timeout: float = ADMIT_TIMEOUT,
    poll_seconds: float = 0.2,
    stop_grace: float = STOP_GRACE,
) -> int:
    """Measures peak process-tree RSS, guarded by lock, admission, and 2x cap watchdog."""
    if _refuse_direct_godot(cmd):
        return EXIT_GODOT_DIRECT_REFUSED

    # Nested run bypass
    if os.environ.get(ENV_MEMGUARD_HELD):
        res = subprocess.run(cmd)
        return res.returncode

    current_budget_gib, is_unmeasured = get_step_budget(step)
    if is_unmeasured:
        budget_gib = DEFAULT_UNMEASURED_BUDGET_GIB
        cap_budget_gib = DEFAULT_UNMEASURED_BUDGET_GIB * 2.0
        print(
            f"memguard: WARNING: step '{step}' is UNMEASURED — using {budget_gib:.1f} GiB default budget "
            f"(cap {cap_budget_gib:.1f} GiB)",
            file=sys.stderr
        )
    else:
        budget_gib = current_budget_gib
        cap_budget_gib = current_budget_gib * 2.0

    lock_file = get_lock_file()
    os.makedirs(os.path.dirname(lock_file), exist_ok=True)

    wait_start = now()
    lock_fd = open(lock_file, "a+")
    entry_id = None

    try:
        # 1. Acquire machine-wide exclusive lock
        fcntl.flock(lock_fd.fileno(), fcntl.LOCK_EX)
        try:
            lock_fd.seek(0)
            lock_fd.truncate()
            lock_fd.write(f"{os.getpid()}\n")
            lock_fd.flush()
        except Exception:
            pass

        # 2. Wait for room (admission)
        last_logged_elapsed = 0.0
        while True:
            mem = read_memory()
            if mem.available_bytes is None:
                # Platform unreadable: serialize with lock only
                break

            floor_bytes = get_floor_bytes(mem.total_bytes)
            budget_bytes = int(budget_gib * (1024**3))
            required_bytes = budget_bytes + floor_bytes

            if mem.available_bytes >= required_bytes and (mem.pressure_level is None or mem.pressure_level < 4):
                # Room admitted
                break

            elapsed = now() - wait_start
            if elapsed >= admit_timeout:
                need_gib = required_bytes / (1024**3)
                have_gib = mem.available_bytes / (1024**3)
                msg = (
                    f"memguard: not enough free memory for {step} "
                    f"(need {need_gib:.1f} GiB, have {have_gib:.1f} GiB) — "
                    f"other programs are using it; close some or try later"
                )
                print(msg, file=sys.stderr)
                _log_run(step, budget_gib, 0.0, int(elapsed * 1000), "timeout")
                sys.exit(EXIT_ADMIT_TIMEOUT)

            if elapsed - last_logged_elapsed >= 30.0:
                last_logged_elapsed = elapsed
                need_gib = required_bytes / (1024**3)
                have_gib = mem.available_bytes / (1024**3)
                print(
                    f"memguard: waiting for memory for {step}: need {need_gib:.1f} GiB, have {have_gib:.1f} GiB",
                    file=sys.stderr
                )

            sleep(POLL_SECONDS)

        waited_ms = int((now() - wait_start) * 1000)
        entry_id = _try_admit(step, budget_gib, False, MemoryInfo())[0]  # recorded in the ledger for parallel steps

        # 3. Launch child in own process group and run watchdog (0.2s sampling, 2x cap)
        child_env = os.environ.copy()
        child_env[ENV_MEMGUARD_HELD] = step

        proc = subprocess.Popen(cmd, start_new_session=True, env=child_env)

        critical_pressure_count = 0
        peak_rss = 0
        cap_bytes = int(cap_budget_gib * (1024**3))

        while proc.poll() is None:
            sleep(poll_seconds)

            current_rss = get_process_tree_rss(proc.pid)
            if current_rss > peak_rss:
                peak_rss = current_rss

            mem = read_memory()
            cause = None

            if mem.pressure_level is not None and mem.pressure_level >= 4:
                critical_pressure_count += 1
                if critical_pressure_count >= 2:
                    cause = "critical memory pressure"
            else:
                critical_pressure_count = 0

            if not cause and mem.available_bytes is not None:
                floor_bytes = get_floor_bytes(mem.total_bytes)
                if mem.available_bytes < (floor_bytes / 2):
                    cause = "available below floor"

            if not cause and current_rss > cap_bytes:
                cause = "tree RSS exceeded budget"

            if cause:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass

                grace_start = now()
                while now() - grace_start < stop_grace:
                    if proc.poll() is not None:
                        break
                    sleep(0.2)

                if proc.poll() is None:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    try:
                        proc.wait(timeout=5.0)
                    except Exception:
                        pass

                peak_gib = peak_rss / (1024**3)
                print(f"memguard: stopped {step} — {cause}; peak {peak_gib:.1f} GiB", file=sys.stderr)
                _log_run(step, budget_gib, peak_gib, waited_ms, f"stopped:{cause}")
                sys.exit(EXIT_STOPPED_BY_GUARD)

        proc.wait()
        peak_gib = round(peak_rss / (1024**3), 3)

        if proc.returncode != 0:
            print(f"memguard measure: command failed with returncode {proc.returncode}", file=sys.stderr)
            _log_run(step, budget_gib, peak_gib, waited_ms, f"failed:{proc.returncode}")
            return proc.returncode

        margin_budget = peak_gib * BUDGET_MARGIN
        new_budget_gib = math.ceil(margin_budget * 2.0) / 2.0
        if new_budget_gib < 0.5:
            new_budget_gib = 0.5

        budgets = load_budgets()
        existing = budgets.get(step)
        existing_budget = None
        if existing is not None:
            existing_budget = existing.get("budget_gib") if isinstance(existing, dict) else float(existing)

        # Raise-only unless --replace is given
        if existing_budget is not None and not is_unmeasured and not replace and new_budget_gib <= existing_budget:
            _log_run(step, existing_budget, peak_gib, waited_ms, "measured")
            print(
                f"memguard: measured {step}: peak {peak_gib:.3f} GiB <= existing budget {existing_budget:.1f} GiB "
                f"(kept existing budget; pass --replace to overwrite)"
            )
            return 0

        budgets[step] = {
            "budget_gib": new_budget_gib,
            "peak_gib": peak_gib,
            "date": datetime.date.today().isoformat(),
            "machine": f"{platform.system().lower()} {platform.machine()}",
            "status": "measured"
        }
        save_budgets(budgets)
        _log_run(step, new_budget_gib, peak_gib, waited_ms, "measured")
        print(f"memguard: measured {step}: peak {peak_gib:.3f} GiB, budget {new_budget_gib:.1f} GiB (written to tools/memguard_budgets.json)")
        return 0
    finally:
        _deregister(entry_id)
        try:
            fcntl.flock(lock_fd.fileno(), fcntl.LOCK_UN)
        except Exception:
            pass
        try:
            lock_fd.close()
        except Exception:
            pass


def cmd_doctor() -> int:
    print("=== memguard doctor ===")
    mem = read_memory()
    plat = platform.system().lower()
    mach = platform.machine()
    print(f"Platform: {plat} ({mach})")

    if mem.total_bytes is not None:
        total_gib = mem.total_bytes / (1024**3)
        print(f"Total RAM: {total_gib:.1f} GiB")
    else:
        print("Total RAM: unknown")

    if mem.available_bytes is not None and mem.total_bytes is not None:
        avail_gib = mem.available_bytes / (1024**3)
        avail_pct = (mem.available_bytes / mem.total_bytes) * 100
        print(f"Available: {avail_gib:.1f} GiB ({avail_pct:.1f}%)")
    else:
        print("Available: unknown")

    floor_bytes = get_floor_bytes(mem.total_bytes)
    floor_gib = floor_bytes / (1024**3)
    print(f"Floor: {floor_gib:.1f} GiB")

    if mem.pressure_level is not None:
        print(f"Memory pressure level: {mem.pressure_level}")
    else:
        print("Memory pressure level: unknown")

    # Sanity check against memory_pressure -Q on macOS
    if plat == "darwin" and mem.available_bytes is not None and mem.total_bytes is not None:
        try:
            res = subprocess.run(["memory_pressure", "-Q"], capture_output=True, text=True, check=False)
            if res.returncode == 0 and res.stdout:
                m = re.search(r"percentage:\s*(\d+)%", res.stdout)
                if m:
                    free_pct = int(m.group(1))
                    avail_pct = (mem.available_bytes / mem.total_bytes) * 100
                    if avail_pct > free_pct + 10:
                        diff = avail_pct - free_pct
                        print(
                            f"Warning: available memory percentage ({avail_pct:.1f}%) exceeds "
                            f"memory_pressure -Q free percentage ({free_pct}%) by > 10 points ({diff:.1f} points)"
                        )
                    else:
                        print(f"Cross-check OK: available ({avail_pct:.1f}%) <= memory_pressure -Q ({free_pct}%) + 10")
        except Exception as e:
            print(f"Could not run memory_pressure -Q: {e}")

    # Check lock holder
    lock_file = get_lock_file()
    holder_pid = None
    if os.path.isfile(lock_file):
        try:
            test_fd = open(lock_file, "a+")
            try:
                fcntl.flock(test_fd.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                fcntl.flock(test_fd.fileno(), fcntl.LOCK_UN)
            except (BlockingIOError, IOError):
                test_fd.seek(0)
                line = test_fd.readline().strip()
                if line:
                    holder_pid = line
            finally:
                test_fd.close()
        except Exception:
            pass

    if holder_pid:
        print(f"Current lock holder: PID {holder_pid}")
    else:
        print("Current lock holder: None (lock is free)")

    try:
        steps = running_steps()
    except Exception as e:
        steps = []
        print(f"Could not read the ledger {get_ledger_file()}: {e}")
    if steps:
        print("Running guarded steps:")
        for e in steps:
            print(f"  {e.get('step')} — {e.get('mode')}, budget {float(e.get('budget_gib', 0.0)):.1f} GiB, "
                  f"PID {e.get('pid')}, since {e.get('started')}")
    else:
        print("Running guarded steps: none")

    # Budgets table
    print("\nConfigured Budgets:")
    budgets = load_budgets()
    if not budgets:
        print("  (no budgets configured)")
    else:
        print(f"  {'Step':<20} {'Budget':<10} {'Peak':<10} {'Status':<12} {'Machine'}")
        print(f"  {'-'*20} {'-'*10} {'-'*10} {'-'*12} {'-'*20}")
        for step, data in sorted(budgets.items()):
            if isinstance(data, dict):
                bg = f"{data.get('budget_gib', 8.0):.1f} GiB"
                pk = f"{data.get('peak_gib', 0.0):.3f} GiB" if "peak_gib" in data else "-"
                st = data.get("status", "measured")
                mc = data.get("machine", "-")
                print(f"  {step:<20} {bg:<10} {pk:<10} {st:<12} {mc}")
            else:
                print(f"  {step:<20} {float(data):.1f} GiB")

    return 0


def main():
    usage = ("Usage: memguard [run [--parallel] [--admit-timeout <seconds>] <step> -- <cmd...> | "
             "measure [--replace] <step> -- <cmd...> | doctor]")
    if len(sys.argv) < 2:
        print(usage, file=sys.stderr)
        sys.exit(1)

    subcmd = sys.argv[1]
    if subcmd == "doctor":
        sys.exit(cmd_doctor())
    elif subcmd in ("run", "measure"):
        replace = False
        parallel = False
        admit_timeout = ADMIT_TIMEOUT
        args = sys.argv[2:]
        # Options come before the step name; everything after "--" is the command
        while args and args[0].startswith("--") and args[0] != "--":
            opt = args.pop(0)
            if subcmd == "measure" and opt == "--replace":
                replace = True
            elif subcmd == "run" and opt == "--parallel":
                parallel = True
            elif subcmd == "run" and opt == "--admit-timeout" and args:
                try:
                    admit_timeout = float(args.pop(0))
                except ValueError:
                    admit_timeout = -1.0
                if admit_timeout < 0:
                    print("memguard run: --admit-timeout takes a number of seconds, 0 for no limit", file=sys.stderr)
                    sys.exit(1)
            else:
                print(f"memguard {subcmd}: unknown option {opt}\n{usage}", file=sys.stderr)
                sys.exit(1)
        if subcmd == "measure" and "--replace" in args[: args.index("--") if "--" in args else len(args)]:
            replace = True
            args.remove("--replace")

        if len(args) < 1 or "--" not in args:
            print(usage, file=sys.stderr)
            sys.exit(1)

        step = args[0]
        dash_idx = args.index("--")
        cmd = args[dash_idx + 1 :]
        if not cmd:
            print(f"memguard {subcmd}: no command specified after '--'", file=sys.stderr)
            sys.exit(1)

        if subcmd == "run":
            code = run_guarded(step, cmd, admit_timeout=admit_timeout, parallel=parallel)
            sys.exit(code)
        else:
            code = measure_step(step, cmd, replace=replace)
            sys.exit(code)
    else:
        print(f"Unknown memguard command: {subcmd}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()

