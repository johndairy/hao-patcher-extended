"""Verify golden-gate-model-gates-mbp111 edit spec and target platform_data consistency."""
import json
from pathlib import Path
import unittest

PATCH = Path(__file__).resolve().parents[1]
TOP = PATCH.parents[1]


class ModelGatesMbp111Test(unittest.TestCase):
    def test_spec_matches_target_rename(self):
        target = json.loads((TOP / 'pipeline/targets/mbp111.json').read_text())
        spec = json.loads((PATCH / 'edits/cache-01.json').read_text())
        before_hex = target['model'].encode().hex()
        after_hex = target['platform_data']['model_gates']['renamed'].encode().hex()
        self.assertEqual(len(before_hex), len(after_hex))
        sites = next(iter(spec['edits'][0]['resolved'].values()))
        self.assertEqual(len(sites), 3)
        for site in sites:
            self.assertEqual((site['before'], site['after']), (before_hex, after_hex))


if __name__ == '__main__':
    unittest.main()
