#!/usr/bin/env python3
"""
tools/godot_user_dir.py — Shared Godot user-data directory resolver (Item 153 / F148).

Reads config/name="<name>" under [application] in game/project.godot so test
tools find the same user:// folder Godot uses, including in renamed copies of
the project. Falls back to "Tenth Spring" when the file, section, or key is
missing. Stdlib only (safe under python3 -I).
"""

import os
import re
import sys

DEFAULT_PROJECT_NAME = "Tenth Spring"

_SECTION_RE = re.compile(r"^\[([^\]]+)\]\s*$")
_CONFIG_NAME_RE = re.compile(r'^config/name\s*=\s*"((?:\\.|[^"\\])*)"\s*(?:;.*)?$')


def default_project_godot_path():
    """Returns the default game/project.godot path relative to this repo."""
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return os.path.join(repo_root, "game", "project.godot")


def read_project_name(project_godot_path=None, default=DEFAULT_PROJECT_NAME):
    """Reads [application] config/name from project.godot, or returns default."""
    path = default_project_godot_path() if project_godot_path is None else os.fspath(project_godot_path)
    if not path or not os.path.isfile(path):
        return default
    try:
        with open(path, "r", encoding="utf-8-sig", errors="replace") as fh:
            in_application = False
            for raw_line in fh:
                stripped = raw_line.strip()
                if not stripped or stripped.startswith(";"):
                    continue
                sec_match = _SECTION_RE.match(stripped)
                if sec_match is not None:
                    in_application = sec_match.group(1).strip() == "application"
                    continue
                if in_application:
                    name_match = _CONFIG_NAME_RE.match(stripped)
                    if name_match is not None:
                        parsed = re.sub(r"\\(.)", r"\1", name_match.group(1))
                        return parsed if parsed.strip() else default
    except OSError:
        return default
    return default


def get_godot_user_dir(project_godot_path=None):
    """Computes Godot's user data directory for project.godot's config/name."""
    app_name = read_project_name(project_godot_path)
    if sys.platform.startswith("linux"):
        xdg_data = os.environ.get("XDG_DATA_HOME")
        if not xdg_data:
            xdg_data = os.path.expanduser("~/.local/share")
        return os.path.join(xdg_data, "godot", "app_userdata", app_name)
    elif sys.platform == "darwin":
        return os.path.join(
            os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
            app_name,
        )
    elif sys.platform == "win32":
        appdata = os.environ.get("APPDATA")
        if not appdata:
            appdata = os.path.expanduser("~\\AppData\\Roaming")
        return os.path.join(appdata, "Godot", "app_userdata", app_name)
    else:
        xdg_data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
        return os.path.join(xdg_data, "godot", "app_userdata", app_name)
