#!/usr/bin/env python3
"""What someone who downloads the engine does, on Windows: open it, export it with
the settings of the README, and play.

    python tests/check_export.py --godot path/to/godot

It works on a copy of the source archive (git archive: without tests/ and
.github/, see .gitattributes), with the changes that aren't committed yet but
not the new files. Godot's export templates must be installed. It checks that:
  - the project opens without them, and without an error
  - the exported game starts
  - every stage and card plays, those packed in the exe, then those of an ecl
    folder next to it, with a card that's only there (tests/exported_game.gd)
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
from io import BytesIO
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LEFT_OUT = ["tests", ".github"]
LIBRARY = "bullet_core/bin/bullet_core.windows.x86_64.dll"
EXE = "Game.exe"
NEW_CARD = "zz_only_outside.ir5f"
PRESET = """[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="{include}"
exclude_filter="{exclude}"
export_path=""
script_export_mode=2

[preset.0.options]

binary_format/embed_pck=true
binary_format/architecture="x86_64"
application/modify_resources=false
"""
SCENE = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://exported_game.gd" id="1"]

[node name="Check" type="Node"]
script = ExtResource("1")
"""


def stop(message, output=""):
    lines = [line for line in output.splitlines() if "savepack" not in line and "reimport" not in line]   # one for each file
    print("\n".join(lines)[-15000:])
    sys.exit("FAILED: " + message)


def git(*command):
    return subprocess.run(["git", "-C", str(ROOT), *command], check=True, stdout=subprocess.PIPE).stdout


def run(command, what, folder, log=None):
    """Its output. It must end by itself, well, and without an error in it."""
    env = dict(os.environ, **({"APPDATA": str(folder)} if log else {}))   # the game: a user folder of its own
    try:
        done = subprocess.run([str(c) for c in command], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
    except subprocess.TimeoutExpired as late:
        stop(what + ": it doesn't end", (late.stdout or b"").decode("utf-8", "replace"))
    output = log.read_text(encoding="utf-8", errors="replace") if log and log.exists() else done.stdout.decode("utf-8", "replace")
    errors = [line for line in output.splitlines() if re.search(r"\bERROR\b", line)]
    if done.returncode != 0 or errors:
        stop(f"{what}: exit code {done.returncode}, {len(errors)} errors", output)
    print("ok", what, flush=True)
    return output


def readme_filters(project):
    """The two filters of "Exporting a game", as the README gives them."""
    text = (project / "README.md").read_text(encoding="utf-8").split("## Exporting a game")[1]
    blocks = [" ".join(b.split()) for b in re.findall(r"```\n(.*?)```", text, re.S)]
    return blocks[0], blocks[1]


def export(godot, project, folder, what):
    folder.mkdir()
    run([godot, "--headless", "--path", project, "--export-release", "Windows Desktop", folder / EXE], what, folder)
    if not (folder / EXE).exists() or not (folder / Path(LIBRARY).name).exists():
        stop(what + ": the exe or the .dll isn't there")


def scripts_in(ecl):
    """The stages and cards of a folder, as the game names them. A pack's: only its folder."""
    found = {f"res://ecl/{kind}/{f.name}" for kind in ("stages", "cards") for f in (ecl / kind).iterdir() if f.suffix in (".ir5f", ".txt")}
    return found | {f"res://ecl/packs/{f.name}" for f in (ecl / "packs").iterdir()}


def play(folder, ecl, place, version):
    log = folder / "log.txt"
    output = run([folder / EXE, "--headless", "--log-file", log], f"every script plays, {place} the exe", folder, log)
    said = [line[6:] for line in output.splitlines() if line.startswith("CHECK ")]
    wrong = [line for line in said if line.startswith("WRONG")]
    played = {line[7:].split("#")[0] for line in said if line.startswith("played ")}
    if wrong or f"folder {place}" not in said or f"core {version}" not in said or "end, 0 errors" not in said:
        stop(f"{place} the exe: {wrong or said[:2] + said[-1:]}", output)
    if played != scripts_in(ecl):
        stop(f"{place} the exe: not played: {scripts_in(ecl) - played}, not expected: {played - scripts_in(ecl)}", output)
    print(f"   {len(played)} scripts and packs, BulletCore {version}")


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN"), help="the Godot program (or GODOT_BIN)")
    godot = parser.parse_args().godot
    if not godot:
        parser.error("--godot is needed")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temporary:
        base = Path(temporary)
        project = base / "project"
        commit = git("stash", "create").decode().strip() or "HEAD"   # makes a commit of the changes, and touches nothing
        with tarfile.open(fileobj=BytesIO(git("archive", "--worktree-attributes", "--format=tar", commit))) as archive:
            archive.extractall(project, filter="data")
        there = [name for name in LEFT_OUT if (project / name).exists()]
        if there:
            stop(f"the source archive has {there}")
        source = (project / "bullet_core/src/bullet_core.cpp").read_text(encoding="utf-8")
        version = re.search(r"\bCORE_VERSION\s*=\s*(\d+);", source).group(1)
        include, exclude = readme_filters(project)
        (project / "export_presets.cfg").write_text(PRESET.format(include=include, exclude=exclude), encoding="utf-8")
        run([godot, "--headless", "--path", project, "--import"], "the project opens", base)

        export(godot, project, base / "game", "it exports")
        log = base / "game/log.txt"
        run([base / "game" / EXE, "--headless", "--quit-after", "300", "--log-file", log], "the game starts", base / "game", log)

        shutil.copy(ROOT / "tests/exported_game.gd", project)
        (project / "exported_game.tscn").write_text(SCENE, encoding="utf-8")
        settings = project / "project.godot"
        text, count = re.subn(r'run/main_scene=".*"', 'run/main_scene="res://exported_game.tscn"', settings.read_text(encoding="utf-8"))
        assert count == 1
        settings.write_text(text, encoding="utf-8")
        export(godot, project, base / "check", "it exports with the check")
        play(base / "check", project / "ecl", "inside", version)
        shutil.copytree(project / "ecl", base / "check/ecl")
        cards = base / "check/ecl/cards"
        shutil.copy(sorted(cards.glob("*.ir5f"))[0], cards / NEW_CARD)
        play(base / "check", base / "check/ecl", "outside", version)
    print("\nTHE EXPORTED GAME WORKS")


if __name__ == "__main__":
    main()
