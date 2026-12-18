import sys
from pathlib import Path
import unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import sample
import baseline
from unittest.mock import patch

class SamplerTests(unittest.TestCase):
    def test_physical_footprint_not_peak(self):
        self.assertEqual(sample.footprint("Physical footprint:   12.5M\nPhysical footprint (peak): 150M"), 12.5)
        self.assertEqual(sample.footprint("Physical footprint:  1536K"), 1.5)
        with self.assertRaises(ValueError):
            sample.footprint("Physical footprint (peak): 150M")

    def test_delayed_exit_does_not_lose_samples(self):
        with patch('baseline.os.kill', side_effect=[None, ProcessLookupError()]), patch('baseline.time.sleep'):
            self.assertTrue(baseline.wait_for_exit(101))

    def test_tree_ignores_other_apps(self):
        self.assertEqual(sample.tree(10, "10 1\n20 1\n21 20\n12 11\n11 10"), [10, 11, 12])

if __name__ == '__main__':
    unittest.main()
