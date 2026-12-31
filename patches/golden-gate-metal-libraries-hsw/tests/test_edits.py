"""Verify golden-gate-metal-libraries-hsw declared files match kc-hook.sh."""
import json
from pathlib import Path
import re
import unittest

PATCH = Path(__file__).resolve().parents[1]


class HaswellMetalLibrariesTest(unittest.TestCase):
    def test_declared_runtime_paths_match_hook(self):
        meta = json.loads((PATCH / 'patch.json').read_text())
        hook = (PATCH / 'src/kc-hook.sh').read_text()
        hook_paths = re.findall(r'^relative=(\S+)$', hook, re.M)
        rt_paths = [f['path'] for f in meta['files'] if f['origin']['row'] == 'metal_quad_runtime_haswell']
        self.assertEqual(rt_paths, hook_paths)
        self.assertIn('AppleIntelHD5000GraphicsGLDriver.bundle/Contents/MacOS/iCBE.dylib', rt_paths[1])


if __name__ == '__main__':
    unittest.main()
