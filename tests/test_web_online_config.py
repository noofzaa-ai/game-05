"""Web build guard: never export a staging build without the enabled online config (2026-12-12 offline-L1 incident).
python -X utf8 -m unittest tests.test_web_online_config. No Godot needed."""
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'pipeline'))
import build_web  # noqa: E402


class WebOnlineConfig(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / 'data').mkdir()

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, config):
        (self.root / 'data/online.local.json').write_text(json.dumps(config))

    def test_missing_config_refuses_build(self):
        with self.assertRaises(RuntimeError):
            build_web.check_online_config(self.root)

    def test_disabled_config_refuses_build(self):
        self.write({'version': 1, 'enabled': False, 'host': 'api.example.com', 'port': 443, 'scheme': 'https', 'client_key': ''})
        with self.assertRaises(RuntimeError):
            build_web.check_online_config(self.root)

    def test_enabled_config_passes(self):
        self.write({'version': 1, 'enabled': True, 'host': 'api.example.com', 'port': 443, 'scheme': 'https', 'client_key': 'k'})
        self.assertTrue(build_web.check_online_config(self.root))

    def test_allow_offline_is_explicit(self):
        self.assertFalse(build_web.check_online_config(self.root, allow_offline=True))

    def test_core_pack_check(self):
        good, bad = self.root / 'good.pck', self.root / 'bad.pck'
        good.write_bytes(b'GDPC....res://data/online.local.json....')
        bad.write_bytes(b'GDPC....res://data/online.json....')
        self.assertTrue(build_web.core_has_online_config(good))
        self.assertFalse(build_web.core_has_online_config(bad))

    def test_shipped_online_json_stays_disabled(self):
        # The committed default must stay offline (no key in git); the build guard above is what enables staging.
        config = json.loads((ROOT / 'data/online.json').read_text(encoding='utf-8-sig'))
        self.assertFalse(config['enabled'])


if __name__ == '__main__':
    unittest.main()
