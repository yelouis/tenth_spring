#!/usr/bin/env python3
"""
tools/demo_screenshot.py — Capture map view screenshot harness.
Contract: docs/implementation_plan_world_generation.md §7.4 & docs/agent_execution_guide.md §6
"""

import argparse
import os
import shutil
import subprocess
import sys

def parse_args():
    parser = argparse.ArgumentParser(
        description="Capture windowed screenshots of the Tenth Spring map view."
    )
    parser.add_argument(
        "--out-dir",
        required=False,
        default=None,
        help="Directory to save screenshots (must be outside repository tree; optional when --walk-bench is set)."
    )
    parser.add_argument(
        "--zoom",
        type=str,
        action="append",
        dest="zooms",
        help="Zoom level to capture (can be specified multiple times, e.g. --zoom 1 --zoom 0.5 --zoom 0.0625). Defaults to ['1']."
    )
    parser.add_argument(
        "--preview-cleared",
        action="store_true",
        help="Preview cleared look in demo mode."
    )
    parser.add_argument(
        "--demo-dir",
        type=str,
        default=None,
        help="Optional custom demo directory (e.g., user://demo_dc). Passed through to Godot."
    )
    parser.add_argument(
        "--frames",
        type=int,
        default=10,
        help="Number of frames to wait after settling before capturing screenshot (default: 10)."
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=None,
        help="Seconds after launch at which the harness gives up with exit code 3 instead of hanging (default: 120, set by the game)."
    )
    parser.add_argument(
        "--screen",
        choices=["map", "town_map", "board", "city", "hub", "battle", "starter", "rom_setup", "title", "opening", "home_pick"],
        default="map",
        help="Screen to capture (map, town_map, board, city, hub, battle, starter, rom_setup, title, opening, or home_pick, default: map)."
    )
    parser.add_argument(
        "--rom-stage",
        choices=["empty", "one_chosen", "importing", "wrong_file"],
        default=None,
        help="Preview state for --screen rom_setup (empty, one_chosen, importing, or wrong_file)."
    )
    parser.add_argument(
        "--focus",
        choices=["most_visited", "most_buildings", "far_buildings", "waypost", "landmark"],
        default=None,
        help="Focus cell selection mode (most_visited, most_buildings, far_buildings, waypost, landmark, default: most_visited)."
    )
    parser.add_argument(
        "--filename",
        type=str,
        default=None,
        help="Optional explicit output PNG filename (e.g. shot_z2_mb_cleared.png)."
    )
    parser.add_argument(
        "--area",
        type=str,
        default=None,
        help="Optional caricature area id to focus (e.g. camp:washington-dc). Passed through to Godot."
    )
    parser.add_argument(
        "--interior",
        type=str,
        default=None,
        help="Optional interior id to capture (e.g. dc:washington-monument or washington-monument)."
    )
    parser.add_argument(
        "--floor",
        type=int,
        default=None,
        help="Optional 0-based floor index when --interior is set (default: 0)."
    )
    parser.add_argument(
        "--interior-view",
        choices=["whole", "compare", "door"],
        default=None,
        help="Optional interior camera framing (whole, compare, or door)."
    )
    parser.add_argument(
        "--interior-fallback",
        action="store_true",
        help="Force procedural fallback indoor atlas when --interior is set (no ROM)."
    )
    parser.add_argument(
        "--no-rom",
        action="store_true",
        help="Render without ROM assets (uses original/procedural stand-ins outdoors and indoors, hides BW street Pokemon)."
    )
    parser.add_argument(
        "--tile",
        type=str,
        default=None,
        help="Optional area-local X,Y tile center when --area is set (e.g. --tile 32,32)."
    )
    parser.add_argument(
        "--resolution",
        type=str,
        default=None,
        help="Window/capture resolution WxH (default: 960x640 for the screens laid out on it: battle, starter, rom_setup, hub, title, opening and home_pick; 1280x720 otherwise; --screenshot captures at WxH, --walk-shot keeps the scaled 960x640 view inside WxH)."
    )
    parser.add_argument(
        "--walk-bench",
        action="store_true",
        help="Run demo-only windowed walking benchmark (40 tiles + seam + 40 tiles + door enter/exit)."
    )
    parser.add_argument(
        "--walk-shot",
        type=str,
        default=None,
        help="Capture a demo-only walking scenario screenshot (e.g., day, dusk, night, seam_route, wall_bump, ledge_hop, landing_dust)."
    )
    parser.add_argument(
        "--time",
        type=int,
        default=None,
        help="Optional minute of day (0-1439) for --walk-shot or --walk-bench."
    )
    parser.add_argument(
        "--sprite",
        type=int,
        choices=[0, 1],
        default=None,
        help="Optional player sprite index (0=Character 1, 1=Character 2) for --walk-shot, --walk-bench, or --screen hub."
    )
    parser.add_argument("--battle-zone", type=str, default=None, help="Battle zone for --screen battle (default: cemetery).")
    parser.add_argument("--battle-wild", type=str, default=None, help="Wild encounter <dex>,<level> for --screen battle (e.g. 92,5).")
    parser.add_argument("--battle-seed", type=int, default=None, help="Deterministic RNG seed for --screen battle.")
    parser.add_argument("--battle-stage", type=str, default=None, help="Preview stage for --screen battle (start..ghost_fog).")
    parser.add_argument("--battle-distortion", action="store_true", help="Enable Distortion Field overlay for --screen battle.")
    return parser.parse_args()

def main():
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    args = parse_args()

    # 1. Enforce Repo Isolation Rule: out-dir must be outside repository tree (exit 2)
    real_repo = os.path.realpath(repo_root)
    real_out = None
    if not args.walk_bench and not args.out_dir:
        print("[FAIL] --out-dir is required unless --walk-bench is set", file=sys.stderr)
        sys.exit(2)
    if args.out_dir:
        out_dir = os.path.abspath(args.out_dir)
        real_out = os.path.realpath(out_dir)
        try:
            common = os.path.commonpath([real_out, real_repo])
        except ValueError:
            common = ""
        if common == real_repo:
            print(
                f"[FAIL] screenshot path must be outside the repository: {out_dir}",
                file=sys.stderr
            )
            sys.exit(2)
        os.makedirs(real_out, exist_ok=True)

    # 2. Memory Guard check: ensure execution runs under memguard demo_screenshot step
    if not os.environ.get("TENTH_SPRING_MEMGUARD_HELD"):
        memguard_script = os.path.join(repo_root, "tools", "memguard.py")
        cmd = [
            sys.executable,
            "-I",
            memguard_script,
            "run",
            "demo_screenshot",
            "--",
            sys.executable,
            "-I",
            os.path.abspath(__file__),
        ] + sys.argv[1:]
        res = subprocess.run(cmd)
        sys.exit(res.returncode)

    godot_wrapper = os.path.join(repo_root, "tools", "godot.py")
    resolution = args.resolution
    if not resolution:
        resolution = "960x640" if args.screen in ("battle", "starter", "rom_setup", "hub", "title", "opening", "home_pick") else "1280x720"

    if args.walk_bench:
        zooms = args.zooms if args.zooms else ["2"]
        for z in zooms:
            godot_cmd = [
                sys.executable,
                "-I",
                godot_wrapper,
                "--memguard-step",
                "demo_screenshot",
                "--windowed",
                "--resolution",
                resolution,
                "--",
                "--demo",
                "--walk-bench",
                f"--zoom={z}",
            ]
            if args.timeout is not None:
                godot_cmd.append(f"--timeout={args.timeout}")
            if args.demo_dir:
                godot_cmd.append(f"--demo-dir={args.demo_dir}")
            if args.no_rom:
                godot_cmd.append("--no-rom")
            if args.time is not None:
                godot_cmd.append(f"--time={args.time}")
            if args.sprite is not None:
                godot_cmd.append(f"--sprite={args.sprite}")
            print(f"Running walk benchmark at zoom {z}: {' '.join(godot_cmd)}")
            res = subprocess.run(godot_cmd, cwd=repo_root)
            if res.returncode != 0:
                print(f"[FAIL] Godot walk benchmark failed with code {res.returncode}", file=sys.stderr)
                sys.exit(res.returncode)
        print("[DEMO WALK BENCH OK] All requested walk benchmarks passed.")
        sys.exit(0)

    zooms = args.zooms if args.zooms else ["1"]

    for z in zooms:
        if args.filename:
            out_png = os.path.join(real_out, args.filename)
        elif args.walk_shot:
            out_png = os.path.join(real_out, f"shot_walk_{args.walk_shot}_z{z}.png")
        elif args.interior:
            slug = args.interior.replace(":", "_").replace("/", "_")
            fl = args.floor if args.floor is not None else 0
            out_png = os.path.join(real_out, f"shot_interior_{slug}_f{fl}.png")
        elif args.screen == "town_map":
            out_png = os.path.join(real_out, "shot_town_map.png")
        elif args.screen == "board":
            out_png = os.path.join(real_out, "shot_board.png")
        elif args.screen == "city":
            out_png = os.path.join(real_out, "shot_city.png")
        elif args.screen == "hub":
            out_png = os.path.join(real_out, "shot_hub.png")
        elif args.screen == "battle":
            stage_tag = f"_{args.battle_stage}" if args.battle_stage else ""
            out_png = os.path.join(real_out, f"shot_battle{stage_tag}.png")
        elif args.screen == "starter":
            out_png = os.path.join(real_out, "shot_starter.png")
        elif args.screen == "rom_setup":
            stage_tag = f"_{args.rom_stage}" if args.rom_stage else ""
            out_png = os.path.join(real_out, f"shot_rom_setup{stage_tag}.png")
        elif args.screen in ("title", "opening", "home_pick"):
            out_png = os.path.join(real_out, f"shot_{args.screen}.png")
        else:
            suffix = "_cleared" if args.preview_cleared else ""
            focus_tag = ""
            if args.focus == "most_buildings":
                focus_tag = "_mb"
            elif args.focus == "far_buildings":
                focus_tag = "_far"
            elif args.focus == "waypost":
                focus_tag = "_waypost"
            elif args.focus == "landmark":
                focus_tag = "_landmark"
            elif args.area:
                focus_tag = "_" + args.area.replace(":", "_")
            elif args.focus == "most_visited" and (args.preview_cleared or z in ["1", "2"]):
                focus_tag = "_mv"
            out_png = os.path.join(real_out, f"shot_z{z}{focus_tag}{suffix}.png")
        godot_cmd = [
            sys.executable,
            "-I",
            godot_wrapper,
            "--memguard-step",
            "demo_screenshot",
            "--windowed",
            "--resolution",
            resolution,
            "--",
            "--demo",
            f"--screenshot={out_png}",
            f"--zoom={z}",
            f"--frames={args.frames}",
        ]
        if args.timeout is not None:
            godot_cmd.append(f"--timeout={args.timeout}")
        if args.demo_dir:
            godot_cmd.append(f"--demo-dir={args.demo_dir}")
        if args.preview_cleared:
            godot_cmd.append("--preview-cleared")
        if args.area:
            godot_cmd.append(f"--area={args.area}")
        if args.interior:
            godot_cmd.append(f"--interior={args.interior}")
        if args.floor is not None:
            godot_cmd.append(f"--floor={args.floor}")
        if args.interior_view:
            godot_cmd.append(f"--interior-view={args.interior_view}")
        if args.interior_fallback:
            godot_cmd.append("--interior-fallback")
        if args.no_rom:
            godot_cmd.append("--no-rom")
        if args.tile:
            godot_cmd.append(f"--tile={args.tile}")
        if args.focus:
            godot_cmd.append(f"--focus={args.focus}")
        if args.screen:
            godot_cmd.append(f"--screen={args.screen}")
        if args.rom_stage:
            godot_cmd.append(f"--rom-stage={args.rom_stage}")
        if args.walk_shot:
            godot_cmd.append(f"--walk-shot={args.walk_shot}")
        if args.time is not None:
            godot_cmd.append(f"--time={args.time}")
        if args.sprite is not None:
            godot_cmd.append(f"--sprite={args.sprite}")
        if args.battle_zone:
            godot_cmd.append(f"--battle-zone={args.battle_zone}")
        if args.battle_wild:
            godot_cmd.append(f"--battle-wild={args.battle_wild}")
        if args.battle_seed is not None:
            godot_cmd.append(f"--battle-seed={args.battle_seed}")
        if args.battle_stage:
            godot_cmd.append(f"--battle-stage={args.battle_stage}")
        if args.battle_distortion:
            godot_cmd.append("--battle-distortion")
        print(f"Running screenshot capture at zoom {z}: {' '.join(godot_cmd)}")
        res = subprocess.run(godot_cmd, cwd=repo_root)
        if res.returncode != 0:
            print(f"[FAIL] Godot screenshot capture failed with code {res.returncode}", file=sys.stderr)
            sys.exit(res.returncode)
        if not os.path.isfile(out_png):
            print(f"[FAIL] Expected screenshot not found: {out_png}", file=sys.stderr)
            sys.exit(1)

    print("[DEMO SCREENSHOT OK] All requested screenshots captured successfully.")
    sys.exit(0)

if __name__ == "__main__":
    main()
