import base64
import json
import sys
from pathlib import Path
import unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import config

class ConfigTests(unittest.TestCase):
    def test_only_public_keys(self):
        def token(role):
            encoded = base64.urlsafe_b64encode(json.dumps({"role": role}).encode()).decode().strip("=")
            return f"header.{encoded}.signature"
        self.assertTrue(config.allowed(token("anon")))
        self.assertTrue(config.allowed("sb_publishable_test"))
        for key in [token("service_role"), "sb_secret_test", "abc", "a.%.c", ""]:
            self.assertFalse(config.allowed(key))

if __name__ == '__main__':
    unittest.main()
