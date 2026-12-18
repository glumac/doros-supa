#!/usr/bin/env python3
"""Measure signed release builds, using fake posts even for user-run signed-in checks."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

sys.dont_write_bytecode = True
from baseline import wait_for, wait_for_exit
from sample import measure, report

ROOT = Path(__file__).resolve().parents[3]
HEIC = ROOT / "desktop/macos/.build/phone.heic"


def run(app, signed, index, photo):
    time.sleep(4 * index + (2 if photo else 0))
    token = str(uuid.uuid4()).upper()
    folder = Path(tempfile.gettempdir()) / ("com.doros.native-" + token)
    folder.mkdir(mode=0o700)
    if photo:
        shutil.copyfile(HEIC, folder / "phone.heic")
    flags = ["--signed-in-score"] if signed else ["--isolated", "--baseline"]
    subprocess.run(["open", "-g", "-n", str(app), "--args", *flags, token], check=True)
    results = {}
    pid = None

    def collect(stage, delay, label):
        nonlocal pid
        pid, stamp = wait_for(folder, stage, 120)
        target = stamp + delay
        time.sleep(max(0, target - time.time()))
        if abs(time.time() - target) > 1:
            raise RuntimeError(f"Missed {label} sampling time. Repeat without sleeping.")
        results[label] = measure(pid)
        print(index + 1, label, results[label], flush=True)

    try:
        if photo:
            pid, start = wait_for(folder, "preparing", 45)
            samples = []
            while not (folder / "prepared").exists():
                if time.time() - start > 60 or (folder / "failed").exists():
                    raise RuntimeError("Photo preparation failed")
                samples.append(measure(pid))
                time.sleep(max(0, start + len(samples) - time.time()))
            if not samples:
                raise RuntimeError("Missed the photo peak")
            results["Photo peak"] = max(samples)
            print(index + 1, "Photo peak", max(samples), flush=True)
            collect("photo-closed", 60, "After photo")
            collect("cycles", 60, "After 10 cycles")
        else:
            collect("idle", 60, "Idle")
            collect("focus", 300, "Hidden focus")
            collect("focus", 330, "Last minute")
    finally:
        if pid:
            if not wait_for_exit(pid):
                raise RuntimeError(f"Native probe {pid} did not quit after sampling")
            if folder.exists():
                shutil.rmtree(folder)
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, default=ROOT / "release/native/Doros Native.app")
    parser.add_argument("--signed-in", action="store_true", help="Use only for the user's handoff check")
    parser.add_argument("--only", choices=["background", "photo"])
    args = parser.parse_args()
    if not HEIC.exists():
        sys.exit("Run npm run desktop:native:test to create the synthetic HEIC.")
    subprocess.run(["codesign", "--verify", "--strict", "--verbose=2", args.app], check=True)
    groups = [False, True] if not args.only else [args.only == "photo"]
    with ThreadPoolExecutor(max_workers=6) as pool:
        jobs = [pool.submit(run, args.app, args.signed_in, i, photo) for photo in groups for i in range(3)]
        runs = [job.result() for job in jobs]
    for name in dict.fromkeys(name for result in runs for name in result):
        report(name, [result[name] for result in runs if name in result])
