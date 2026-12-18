#!/usr/bin/env python3
"""Launch three independent, staggered signed prototypes. Only sample their PIDs."""
import concurrent.futures
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

sys.dont_write_bytecode = True
from sample import measure, report


def wait_for(directory, stage, timeout):
    deadline = time.monotonic() + timeout
    while not (directory / stage).exists():
        if (directory / "failed").exists() or time.monotonic() > deadline:
            raise RuntimeError(f"Native probe failed before {stage}")
        time.sleep(0.1)
    pid, stamp = (directory / stage).read_text().split()
    return int(pid), float(stamp)


def wait_for_exit(pid):
    # Signal zero checks existence only. App Nap can delay the scheduled quit.
    for _ in range(120):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        time.sleep(1)
    return False


def run(app, index):
    time.sleep(index * 3)
    token = str(uuid.uuid4()).upper()
    folder = Path(tempfile.gettempdir()) / ("com.doros.native-" + token)
    folder.mkdir(mode=0o700)
    subprocess.run(["open", "-g", "-n", str(app), "--args", "--isolated",
                    "--baseline", token], check=True)
    pid = None
    results = {}
    try:
        for stage, label, seconds in [("idle", "Idle", 60), ("closed", "After five forms", 60),
                                      ("focus", "Hidden focus", 300), ("focus", "Last minute", 330)]:
            pid, stamp = wait_for(folder, stage, 30)
            time.sleep(max(0, stamp + seconds - time.time()))
            if abs(time.time() - stamp - seconds) > 1:
                raise RuntimeError(f"Missed {label} sampling time. Repeat without sleeping.")
            results[label] = measure(pid)
            print(index + 1, label, results[label], flush=True)
    finally:
        if pid and wait_for_exit(pid):
            shutil.rmtree(folder)
        else:
            print("Probe cleanup pending", file=sys.stderr)
    return results


if __name__ == "__main__":
    app = Path(__file__).resolve().parents[3] / "release/native/Doros Native.app"
    subprocess.run(["codesign", "--verify", "--strict", "--verbose=2", app], check=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        runs = list(pool.map(lambda n: run(app, n), range(3)))
    for label in runs[0]:
        report(label, [result[label] for result in runs])
