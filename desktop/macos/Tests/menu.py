#!/usr/bin/env python3
"""Verify the signed app exposes native login and a tomato twice, across a quit."""
import sys
import subprocess
import tempfile
import uuid
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
from baseline import verify_bundle, wait_for, wait_for_exit


def check(app):
    token = str(uuid.uuid4()).upper()
    folder = Path(tempfile.gettempdir()) / ("com.doros.native-" + token)
    folder.mkdir(mode=0o700)
    subprocess.run(["open", "-n", "-g", str(app), "--args", "--isolated", "--baseline",
                    token, "--check-menu"], check=True)
    pid, _ = wait_for(folder, "menu-login-ok", 15)
    if not wait_for_exit(pid):
        raise RuntimeError("Menu test failed to quit")
    (folder / "menu-login-ok").unlink()
    folder.rmdir()
    print("Tomato, sign-in window, menus and simulated background sign-in verified. Probe exited.")


if __name__ == "__main__":
    bundle = Path(sys.argv[1])
    verify_bundle(bundle)
    for _ in range(2):
        check(bundle)
