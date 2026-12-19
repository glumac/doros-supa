import plistlib
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import baseline


class ProbeBundleTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.app = Path(directory.name) / "Doros Native.app"
        (self.app / "Contents").mkdir(parents=True)

    def bundle(self, identifier="com.doros.native", executable="DorosNative", version="6"):
        (self.app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": identifier,
            "CFBundleExecutable": executable,
            "CFBundleVersion": version,
        }))
        return self.app

    @patch("baseline.subprocess.run")
    def test_reject_other_apps_and_old_builds_before_launch(self, run):
        for settings in ({"identifier": "com.doros.desktop"}, {"executable": "Doros"},
                         {"version": "1"}, {"version": "2"}, {"version": "3"},
                         {"version": "4"}, {"version": "unknown"}):
            with self.subTest(**settings), self.assertRaises(SystemExit):
                baseline.verify_bundle(self.bundle(**settings))
        run.assert_not_called()

    @patch("baseline.subprocess.run")
    def test_verify_replacement_and_installed_build_signatures(self, run):
        for version in ["5", "6", "7"]:
            baseline.verify_bundle(self.bundle(version=version))
            run.assert_called_once_with(["codesign", "--verify", "--strict", "--verbose=2", self.app],
                                        check=True)
            run.reset_mock()


if __name__ == "__main__":
    unittest.main()
