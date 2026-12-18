"""Read timing markers from a native process and check for its exit."""
import os
import time


def wait_for(directory, stage, timeout):
    deadline = time.monotonic() + timeout
    while not (directory / stage).exists():
        if (directory / "failed").exists() or time.monotonic() > deadline:
            raise RuntimeError(f"Native probe failed before {stage}")
        time.sleep(0.005 if stage == "preparing" else 0.1)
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
