"""Verify opencore-mbp111 early-kexts list and dependency resolver."""
from pathlib import Path
import runpy
import unittest

PATCH = Path(__file__).resolve().parents[1]
EARLY = runpy.run_path(str(PATCH / 'src/early_kexts.py'))


class EarlyKextsMbp111Test(unittest.TestCase):
    def test_roots_name_haswell_display_kexts(self):
        roots = [l.strip() for l in (PATCH / 'src/early-kexts.txt').read_text().splitlines()
                 if l.strip() and not l.startswith('#')]
        self.assertEqual(roots, [
            'com.apple.driver.AppleIntelFramebufferAzul',
            'com.apple.driver.AppleIntelHD5000Graphics',
        ])
        self.assertEqual(EARLY['dependencies'](roots, set(roots), {}), [])


if __name__ == '__main__':
    unittest.main()
