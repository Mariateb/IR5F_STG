#!/usr/bin/env python3
"""The groups of tests/run_tests.gd side by side, each in its own Godot.

    python tests/run_parallel.py --godot path/to/godot
    python tests/run_parallel.py --godot ... --only core,draw
    python tests/run_parallel.py --godot ... --jobs 4         how many at once
    python tests/run_parallel.py --godot ... --share 2/3      a third of the work (GitHub)
    python tests/run_parallel.py --godot ... -- --quick       options of run_tests.gd

The project must have been imported once (godot --headless --import). Each group
has its own user folder: two of them never write the same file.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent
PARTS = {"core": 4, "player": 4, "golden": 3}   # these play every card: the cards are cut in so many parts
# About how many seconds a part takes, to start with the longest and to share evenly
SECONDS = {"stages": 100, "long": 85, "player": 80, "lasers": 75, "replays": 70, "rollback": 65, "heavy": 65,
           "core": 60, "stg": 55, "golden": 50, "damaged": 35, "two_games": 35, "random": 25, "hitbox": 22, "menus": 26, "scores": 22}
USUAL = 15
TIMEOUT = 1500


def list_tasks(only):
    """(group, part or "") of every group that run_tests.gd has."""
    table = re.search(r"const TESTS := \{(.*?)\n\}", (PROJECT / "tests/run_tests.gd").read_text(encoding="utf-8"), re.S)
    groups = re.findall(r'"(\w+)": "\w+"', table.group(1))
    unknown = [g for g in only if g not in groups]
    if unknown or not groups:
        sys.exit("there's no group " + ", ".join(unknown))
    tasks = []
    for group in only or groups:
        count = PARTS.get(group, 1)
        tasks += [(group, f"{k + 1}/{count}" if count > 1 else "") for k in range(count)]
    return sorted(tasks, key=lambda t: -SECONDS.get(t[0], USUAL))


def take_share(tasks, share):
    """The tasks of share 2 of 3: each one goes to the share with the least to do."""
    number, count = map(int, share.split("/"))
    work = [0] * count
    mine = []
    for task in tasks:
        k = work.index(min(work))
        work[k] += SECONDS.get(task[0], USUAL)
        if k == number - 1:
            mine.append(task)
    return mine


def run(godot, task, options):
    group, part = task
    command = [godot, "--headless", "--path", str(PROJECT), "-s", "tests/run_tests.gd", "--", "--need-core", "--only", group, *options]
    if part:
        command += ["--cards-part", part]
    start = time.time()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        env = dict(os.environ, APPDATA=folder, XDG_DATA_HOME=folder)
        try:
            done = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=TIMEOUT)
            output = done.stdout.decode("utf-8", "replace")
            passed = done.returncode == 0 and "ALL TESTS PASSED" in output
        except subprocess.TimeoutExpired as late:
            output = (late.stdout or b"").decode("utf-8", "replace") + f"\nstopped after {TIMEOUT} s"
            passed = False
    return passed, output, time.time() - start


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN"), help="the Godot program (or GODOT_BIN)")
    parser.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) * 3 // 4))
    parser.add_argument("--only", default="")
    parser.add_argument("--share", default="1/1")
    parser.add_argument("options", nargs="*", help="after --: options of run_tests.gd")
    args = parser.parse_args()
    if not args.godot:
        parser.error("--godot is needed")
    tasks = take_share(list_tasks([g for g in args.only.split(",") if g]), args.share)
    failed = []
    with ThreadPoolExecutor(args.jobs) as pool:
        running = {pool.submit(run, args.godot, task, args.options): " ".join(task).strip() for task in tasks}
        for job in as_completed(running):
            passed, output, seconds = job.result()
            print(f"{'ok    ' if passed else 'FAILED'} {running[job]:<14} {seconds:5.0f} s", flush=True)
            if not passed:
                failed.append(running[job])
                print(output[-20000:], flush=True)
    print(f"\n{len(tasks) - len(failed)} of {len(tasks)} passed" + (": FAILED " + ", ".join(failed) if failed else ""))
    sys.exit(1 if failed or not tasks else 0)


if __name__ == "__main__":
    main()
