#!/usr/bin/env python3
"""
tools/test_check_no_pokemon_names.py — Unit tests for tools/check_no_pokemon_names.py (Item 89 / F113, Item 170a / F158).
Uses strictly synthetic names in temporary fixtures (zero Nintendo names).
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


class TestCheckNoPokemonNames(unittest.TestCase):
    def setUp(self):
        self.repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        self.script = os.path.join(self.repo_root, "tools", "check_no_pokemon_names.py")

    def _init_temp_repo(self, root):
        subprocess.run(["git", "init", "-q"], cwd=root, check=True)
        subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=root, check=True)
        subprocess.run(["git", "config", "user.name", "Test User"], cwd=root, check=True)

    def _write_synthetic_cache(self, cache_dir):
        en_dir = os.path.join(cache_dir, "text", "en")
        os.makedirs(en_dir, exist_ok=True)
        with open(os.path.join(en_dir, "species.json"), "w", encoding="utf-8") as fh:
            json.dump({"1": "Zorbax", "2": "Rugcat", "3": "Krel Moss", "4": "Fliréa"}, fh)
        with open(os.path.join(en_dir, "moves.json"), "w", encoding="utf-8") as fh:
            json.dump({"10": "Void Slash", "11": "Protect"}, fh)
        with open(os.path.join(en_dir, "abilities.json"), "w", encoding="utf-8") as fh:
            json.dump({"20": "Mist Veil", "21": "Sturdy"}, fh)
        with open(os.path.join(en_dir, "items.json"), "w", encoding="utf-8") as fh:
            json.dump({"30": "Star Elixir", "31": "Potion"}, fh)

    def _run_guard(self, repo_dir, cache_dir, allow_path, extra_args=None, tokens_allow_path=None):
        cmd = [
            sys.executable, "-I", self.script,
            "--repo-root", repo_dir,
            "--cache-dir", cache_dir,
            "--allowlist", allow_path,
        ]
        if tokens_allow_path is not None:
            cmd.extend(["--tokens-allowlist", tokens_allow_path])
        if extra_args:
            cmd.extend(extra_args)
        return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    def test_missing_cache_skips_cleanly(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            os.makedirs(repo)
            self._init_temp_repo(repo)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")
            res = self._run_guard(repo, os.path.join(tmp, "no_such_cache"), allow)
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD SKIPPED] no data cache", res.stdout)

    def test_staged_species_and_special_move_item_trigger_fail(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("Rugcat carpet\n")

            bad = os.path.join(repo, "game", "sample.gd")
            with open(bad, "w", encoding="utf-8") as fh:
                fh.write("# Zorbax uses Void Slash with Mist Veil and Star Elixir\n")
            subprocess.run(["git", "add", "game/sample.gd"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (species #1)", res.stdout)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (move #10)", res.stdout)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (ability #20)", res.stdout)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (item #30)", res.stdout)
            self.assertNotIn("Zorbax", res.stdout)

    def test_allowlist_and_single_word_moves_and_docs_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            os.makedirs(os.path.join(repo, "docs"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("Rugcat carpet\n")

            ok_file = os.path.join(repo, "game", "ok.gd")
            with open(ok_file, "w", encoding="utf-8") as fh:
                fh.write('# A Rugcat carpet; ordinary words Protect, Sturdy, Potion; numeric sp1\n')
            doc_file = os.path.join(repo, "docs", "notes.md")
            with open(doc_file, "w", encoding="utf-8") as fh:
                fh.write("Zorbax is fine inside local docs/\n")
            subprocess.run(["git", "add", "game/ok.gd", "docs/notes.md"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD OK] scanned 1 files", res.stdout)

            # Bare non-allowlisted species name must still fail
            with open(ok_file, "w", encoding="utf-8") as fh:
                fh.write('# Bare Rugcat without carpet\n')
            subprocess.run(["git", "add", "game/ok.gd"], cwd=repo, check=True)
            res2 = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res2.returncode, 1, res2.stdout + res2.stderr)
            self.assertIn("[NAME GUARD FAIL] game/ok.gd:1 (species #2)", res2.stdout)

    def test_lowercase_snake_case_identifier_caught(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            f = os.path.join(repo, "game", "id_test.gd")
            with open(f, "w", encoding="utf-8") as fh:
                fh.write("var foo_zorbax_bar := true\n")
            subprocess.run(["git", "add", "game/id_test.gd"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD FAIL] game/id_test.gd:1 (species #1, lowercase)", res.stdout)
            self.assertNotIn("zorbax", res.stdout.lower())

    def test_lowercase_camel_case_and_accent_stripped_caught(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            f = os.path.join(repo, "game", "camel.gd")
            with open(f, "w", encoding="utf-8") as fh:
                fh.write("var ZorbaxCleared := false\nvar flirea_flag := 1\n")
            subprocess.run(["git", "add", "game/camel.gd"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD FAIL] game/camel.gd:1 (species #1, lowercase)", res.stdout)
            self.assertIn("[NAME GUARD FAIL] game/camel.gd:2 (species #4, lowercase)", res.stdout)
            self.assertNotIn("zorbax", res.stdout.lower())
            self.assertNotIn("flirea", res.stdout.lower())

    def test_lowercase_two_part_name_caught(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            f = os.path.join(repo, "game", "twopart.gd")
            with open(f, "w", encoding="utf-8") as fh:
                fh.write("const KEY := \"krel_moss\"\n")
            subprocess.run(["git", "add", "game/twopart.gd"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD FAIL] game/twopart.gd:1 (species #3, lowercase)", res.stdout)
            self.assertNotIn("krel", res.stdout.lower())

    def test_tracked_path_including_non_text_png_caught(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            img_dir = os.path.join(repo, "game", "assets", "original", "interiors")
            os.makedirs(img_dir)
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            png_path = os.path.join(img_dir, "int_zorbax_dais.png")
            with open(png_path, "wb") as fh:
                fh.write(b"\x89PNG\r\n\x1a\n")
            subprocess.run(["git", "add", "game/assets/original/interiors/int_zorbax_dais.png"], cwd=repo, check=True)

            res = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn(
                "[NAME GUARD FAIL] game/assets/original/interiors/int_zorbax_dais.png (species #1, path)",
                res.stdout,
            )

    def test_phrase_allowlist_masks_lowercase_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)

            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("Rugcat carpet\n")
            empty_tokens = os.path.join(tmp, "empty_tokens.txt")
            with open(empty_tokens, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            sample = os.path.join(repo, "game", "phrase.gd")
            with open(sample, "w", encoding="utf-8") as fh:
                fh.write('# Clean Rugcat carpet only\n')
            subprocess.run(["git", "add", "game/phrase.gd"], cwd=repo, check=True)
            res_ok = self._run_guard(repo, cache, allow, ["--staged"], tokens_allow_path=empty_tokens)
            self.assertEqual(res_ok.returncode, 0, res_ok.stdout + res_ok.stderr)

            with open(sample, "w", encoding="utf-8") as fh:
                fh.write('# Rugcat carpet beside foo_rugcat_bar\n')
            subprocess.run(["git", "add", "game/phrase.gd"], cwd=repo, check=True)
            res_fail = self._run_guard(repo, cache, allow, ["--staged"], tokens_allow_path=empty_tokens)
            self.assertEqual(res_fail.returncode, 1, res_fail.stdout + res_fail.stderr)
            self.assertIn("[NAME GUARD FAIL] game/phrase.gd:1 (species #2, lowercase)", res_fail.stdout)
            self.assertEqual(res_fail.stdout.count("(species #2"), 1)

    def test_token_allowlist_masks_lowercase_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)

            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")
            tokens_allow = os.path.join(tmp, "tokens_allow.txt")
            with open(tokens_allow, "w", encoding="utf-8") as fh:
                fh.write("# ordinary word allowed in test\nrugcat # ordinary word\n")

            sample = os.path.join(repo, "game", "tokens.gd")
            with open(sample, "w", encoding="utf-8") as fh:
                fh.write("var foo_rugcat_bar := 1\n")
            subprocess.run(["git", "add", "game/tokens.gd"], cwd=repo, check=True)

            res_ok = self._run_guard(repo, cache, allow, ["--staged"], tokens_allow_path=tokens_allow)
            self.assertEqual(res_ok.returncode, 0, res_ok.stdout + res_ok.stderr)

            # Unlisted species still fails even when token allowlist is active
            with open(sample, "w", encoding="utf-8") as fh:
                fh.write("var foo_rugcat_bar := 1\nvar foo_zorbax_bar := 2\n")
            subprocess.run(["git", "add", "game/tokens.gd"], cwd=repo, check=True)
            res_fail = self._run_guard(repo, cache, allow, ["--staged"], tokens_allow_path=tokens_allow)
            self.assertEqual(res_fail.returncode, 1, res_fail.stdout + res_fail.stderr)
            self.assertIn("[NAME GUARD FAIL] game/tokens.gd:2 (species #1, lowercase)", res_fail.stdout)
            self.assertNotIn("(species #2", res_fail.stdout)

    def test_message_file_catches_pass1_and_pass2_and_passes_clean(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(repo)
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            bad_msg = os.path.join(tmp, "COMMIT_EDITMSG")
            with open(bad_msg, "w", encoding="utf-8") as fh:
                fh.write("fix(guard): rename foo_zorbax_bar (Item 170a)\n\nMentions Void Slash too.\n")
            res_bad = self._run_guard(repo, cache, allow, ["--message-file", bad_msg])
            self.assertEqual(res_bad.returncode, 1, res_bad.stdout + res_bad.stderr)
            self.assertIn("(species #1, lowercase)", res_bad.stdout)
            self.assertIn("(move #10)", res_bad.stdout)

            ok_msg = os.path.join(tmp, "COMMIT_EDITMSG_OK")
            with open(ok_msg, "w", encoding="utf-8") as fh:
                fh.write("fix(guard): rename species #1 identifiers (Item 170a)\n\nWhy: keep public repo clean.\n")
            res_ok = self._run_guard(repo, cache, allow, ["--message-file", ok_msg])
            self.assertEqual(res_ok.returncode, 0, res_ok.stdout + res_ok.stderr)
            self.assertIn("[NAME GUARD OK]", res_ok.stdout)

    def test_character_protagonist_name_refused_any_case(self):
        # F121: forbidden protagonist name refused as a whole word in any case; clean text passes.
        forbidden = bytes.fromhex("6272656e64616e").decode("ascii")
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            cache = os.path.join(tmp, "cache")
            os.makedirs(os.path.join(repo, "game"))
            self._init_temp_repo(repo)
            self._write_synthetic_cache(cache)
            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            sample = os.path.join(repo, "game", "hero.gd")
            with open(sample, "w", encoding="utf-8") as fh:
                fh.write(f'# Character: {forbidden.title()} and {forbidden.upper()} and {forbidden}\n')
            subprocess.run(["git", "add", "game/hero.gd"], cwd=repo, check=True)
            res_fail = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res_fail.returncode, 1, res_fail.stdout + res_fail.stderr)
            self.assertIn("[NAME GUARD FAIL] game/hero.gd:1 (character #gen3-protagonist)", res_fail.stdout)
            self.assertEqual(res_fail.stdout.count("(character #gen3-protagonist)"), 3)

            with open(sample, "w", encoding="utf-8") as fh:
                fh.write('# Character: 1 and Character: 2 (player_a / player_b)\n')
            subprocess.run(["git", "add", "game/hero.gd"], cwd=repo, check=True)
            res_ok = self._run_guard(repo, cache, allow, ["--staged"])
            self.assertEqual(res_ok.returncode, 0, res_ok.stdout + res_ok.stderr)
            self.assertIn("[NAME GUARD OK] scanned 1 files", res_ok.stdout)

    def _load_guard_module(self):
        spec = importlib.util.spec_from_file_location("tenth_spring_name_guard", self.script)
        if spec is None or spec.loader is None:
            raise RuntimeError(f"Unable to load {self.script}")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod

    def _expected_host_user_dir(self, app_name, home_dir, xdg_dir, appdata_dir):
        if sys.platform.startswith("linux"):
            return os.path.join(xdg_dir, "godot", "app_userdata", app_name)
        if sys.platform == "darwin":
            return os.path.join(home_dir, "Library", "Application Support", "Godot", "app_userdata", app_name)
        if sys.platform == "win32":
            return os.path.join(appdata_dir, "Godot", "app_userdata", app_name)
        return os.path.join(xdg_dir, "godot", "app_userdata", app_name)

    def test_user_dir_reads_project_godot_name_and_fallbacks(self):
        mod = self._load_guard_module()
        with tempfile.TemporaryDirectory() as tmp:
            xdg_dir = os.path.join(tmp, "xdg_data")
            appdata_dir = os.path.join(tmp, "appdata")
            renamed = os.path.join(tmp, "project_renamed.godot")
            with open(renamed, "w", encoding="utf-8") as fh:
                fh.write(
                    'config_version=5\n\n[application]\n\n'
                    'config/name="Tenth Spring Item153 Test"\n'
                )

            with mock.patch.dict(
                os.environ,
                {"XDG_DATA_HOME": xdg_dir, "APPDATA": appdata_dir},
                clear=False,
            ):
                got_host = mod.get_godot_user_dir(renamed)
            self.assertTrue(got_host.endswith(os.path.join("app_userdata", "Tenth Spring Item153 Test")))
            if sys.platform == "darwin":
                self.assertEqual(
                    got_host,
                    os.path.join(
                        os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                        "Tenth Spring Item153 Test",
                    ),
                )
            elif sys.platform.startswith("linux"):
                self.assertEqual(
                    got_host,
                    os.path.join(xdg_dir, "godot", "app_userdata", "Tenth Spring Item153 Test"),
                )

            with mock.patch.object(sys, "platform", "darwin"):
                self.assertEqual(
                    mod.get_godot_user_dir(renamed),
                    os.path.join(
                        os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                        "Tenth Spring Item153 Test",
                    ),
                )
            with (
                mock.patch.object(sys, "platform", "linux"),
                mock.patch.dict(os.environ, {"XDG_DATA_HOME": xdg_dir}, clear=False),
            ):
                self.assertEqual(
                    mod.get_godot_user_dir(renamed),
                    os.path.join(xdg_dir, "godot", "app_userdata", "Tenth Spring Item153 Test"),
                )
            with (
                mock.patch.object(sys, "platform", "win32"),
                mock.patch.dict(os.environ, {"APPDATA": appdata_dir}, clear=False),
            ):
                self.assertEqual(
                    mod.get_godot_user_dir(renamed),
                    os.path.join(appdata_dir, "Godot", "app_userdata", "Tenth Spring Item153 Test"),
                )

            no_name = os.path.join(tmp, "project_no_name.godot")
            with open(no_name, "w", encoding="utf-8") as fh:
                fh.write('[application]\nrun/main_scene="res://scenes/main.tscn"\n[display]\nconfig/name="Wrong"\n')
            missing = os.path.join(tmp, "missing_project.godot")
            for path in (no_name, missing):
                with mock.patch.object(sys, "platform", "darwin"):
                    self.assertEqual(
                        mod.get_godot_user_dir(path),
                        os.path.join(
                            os.path.expanduser("~/Library/Application Support/Godot/app_userdata"),
                            "Tenth Spring",
                        ),
                    )
                with (
                    mock.patch.object(sys, "platform", "linux"),
                    mock.patch.dict(os.environ, {"XDG_DATA_HOME": xdg_dir}, clear=False),
                ):
                    self.assertEqual(
                        mod.get_godot_user_dir(path),
                        os.path.join(xdg_dir, "godot", "app_userdata", "Tenth Spring"),
                    )

    def test_cli_default_cache_dir_follows_project_godot_name(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = os.path.join(tmp, "repo")
            home_dir = os.path.join(tmp, "home")
            xdg_dir = os.path.join(tmp, "xdg_data")
            appdata_dir = os.path.join(tmp, "appdata")
            os.makedirs(os.path.join(repo, "game"))
            os.makedirs(home_dir)
            self._init_temp_repo(repo)

            proj_path = os.path.join(repo, "game", "project.godot")
            with open(proj_path, "w", encoding="utf-8") as fh:
                fh.write('config_version=5\n\n[application]\n\nconfig/name="Tenth Spring Item153 Test"\n')

            renamed_cache = os.path.join(
                self._expected_host_user_dir("Tenth Spring Item153 Test", home_dir, xdg_dir, appdata_dir),
                "rom_cache",
            )
            self._write_synthetic_cache(renamed_cache)

            allow = os.path.join(tmp, "allow.txt")
            with open(allow, "w", encoding="utf-8") as fh:
                fh.write("# empty\n")

            sample = os.path.join(repo, "game", "sample.gd")
            with open(sample, "w", encoding="utf-8") as fh:
                fh.write("# Zorbax triggers species #1\n")
            subprocess.run(["git", "add", "game/sample.gd"], cwd=repo, check=True)

            env = os.environ.copy()
            env["HOME"] = home_dir
            env["XDG_DATA_HOME"] = xdg_dir
            env["APPDATA"] = appdata_dir

            # No --cache-dir flag: must find renamed cache via repo's game/project.godot
            res = subprocess.run(
                [
                    sys.executable, "-I", self.script,
                    "--repo-root", repo,
                    "--allowlist", allow,
                    "--staged",
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                env=env,
            )
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (species #1)", res.stdout)

            # Removing project.godot falls back to default "Tenth Spring" cache directory
            os.remove(proj_path)
            fallback_cache = os.path.join(
                self._expected_host_user_dir("Tenth Spring", home_dir, xdg_dir, appdata_dir),
                "rom_cache",
            )
            self._write_synthetic_cache(fallback_cache)
            res_fb = subprocess.run(
                [
                    sys.executable, "-I", self.script,
                    "--repo-root", repo,
                    "--allowlist", allow,
                    "--staged",
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                env=env,
            )
            self.assertEqual(res_fb.returncode, 1, res_fb.stdout + res_fb.stderr)
            self.assertIn("[NAME GUARD FAIL] game/sample.gd:1 (species #1)", res_fb.stdout)


if __name__ == "__main__":
    unittest.main()
