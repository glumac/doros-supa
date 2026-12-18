#!/usr/bin/env python3
"""Read physical footprint (MiB) and CPU (%) for a native Doros process tree."""
import argparse
import os
import re
import statistics
import subprocess
import time


def footprint(summary):
    match = re.search(r"^\s*Physical footprint:\s*([0-9.]+)\s*([BKMGTP]?)", summary, re.M)
    if not match:
        raise ValueError("vmmap did not return Physical footprint")
    size, unit = match.groups()
    return float(size) * 1024 ** ("BKMGTP".index(unit or "B") - 2)


def tree(root, listing):
    children = {}
    for line in listing.splitlines():
        pid, parent = map(int, line.split())
        children.setdefault(parent, []).append(pid)
    result = [root]
    for pid in result:
        result.extend(children.get(pid, []))
    return result


def read(*args):
    run = subprocess.run(args, text=True, capture_output=True, check=False, timeout=15,
                         env=dict(os.environ, LC_ALL="C"))
    if run.returncode:
        raise RuntimeError(f"{' '.join(args)} failed: {run.stderr.strip() or run.stdout.strip()}")
    return run.stdout


def measure(root):
    name = read("ps", "-p", str(root), "-o", "comm=").strip()
    if os.path.basename(name) != "DorosNative":
        raise ValueError(f"PID {root} isn't DorosNative")
    memory = cpu = 0.0
    pids = tree(root, read("ps", "-axo", "pid=,ppid="))
    for pid in pids:
        cpu += float(read("ps", "-p", str(pid), "-o", "%cpu=").strip())
        memory += footprint(read("vmmap", "--summary", str(pid)))
    return memory, cpu


def report(name, samples):
    memory, cpu = zip(*samples)
    print(f"{name}: {list(samples)} (MiB, % CPU), medians "
          f"{statistics.median(memory):.2f} MiB, {statistics.median(cpu):.1f}% CPU", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pid", type=int, nargs="+")
    parser.add_argument("--delay", type=float, default=0, help="seconds before first sample")
    parser.add_argument("--seconds", type=int, default=1, help="sample once per second, report peak")
    args = parser.parse_args()
    peaks = []
    for root in args.pid:
        start = time.monotonic() + args.delay
        readings = []
        for index in range(args.seconds):
            time.sleep(max(0, start + index - time.monotonic()))
            readings.append(measure(root))
        peaks.append(max(readings))
    report("Physical footprint", peaks)
