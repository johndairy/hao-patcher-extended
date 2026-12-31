"""Compile and verify libmetal-framebuffer.dylib with CLT clang/clang++."""
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

TOOL = runpy.run_path(str(Path(__file__).resolve().parents[1] / 'make'))


class BuildFramebufferDylibTest(unittest.TestCase):
    def test_builds_signed_x86_64_dylib(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = TOOL['build'](Path(tmp))
            dylib = out / 'libmetal-framebuffer.dylib'
            self.assertTrue(dylib.is_file())
            rec = json.loads((out / 'build.json').read_text())
            self.assertIn('libmetal-framebuffer.dylib', rec['outputs'])
            subprocess.run(['codesign', '--verify', '--strict', str(dylib)], check=True)
            ot = subprocess.check_output(['otool', '-D', str(dylib)], text=True).splitlines()[-1]
            self.assertEqual(ot, '/usr/lib/libmetal-framebuffer.dylib')


if __name__ == '__main__':
    unittest.main()
