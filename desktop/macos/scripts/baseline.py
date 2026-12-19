"""Read timing markers from a native process and check for its exit."""
import os
import plistlib
import subprocess
import time


def verify_bundle(app):
    """Older builds can ignore probe arguments and launch a regular app."""
    try:
        with (app / "Contents/Info.plist").open("rb") as file:
            info = plistlib.load(file)
    except (OSError, plistlib.InvalidFileException) as error:
        raise SystemExit(f"Cannot read the native bundle at {app}: {error}") from error
    if (not isinstance(info, dict) or info.get("CFBundleIdentifier") != "com.doros.native"
            or info.get("CFBundleExecutable") != "DorosNative"):
        raise SystemExit("Choose Doros Native.app for this test.")
    version = str(info.get("CFBundleVersion", ""))
    if not version.isdecimal() or int(version) < 5:
        raise SystemExit("This copy predates the sign-in fix. Use Doros Native build 5 or later.")
    subprocess.run(["codesign", "--verify", "--strict", "--verbose=2", app], check=True)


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
