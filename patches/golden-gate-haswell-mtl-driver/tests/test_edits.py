"""Verify golden-gate-haswell-mtl-driver edit spec and synthetic weak-dylib injection."""
import json
from pathlib import Path
import runpy
import struct
import tempfile
import unittest

PATCH = Path(__file__).resolve().parents[1]
ADD_WEAK = runpy.run_path(str(PATCH / 'src/add_weak_dylib.py'))


class HaswellMtlDriverEditTest(unittest.TestCase):
    def test_adds_both_weak_dylibs_to_synthetic_macho(self):
        raw = bytearray(4096)
        struct.pack_into('<8I', raw, 0, 0xFEEDFACF, 0x01000007, 3, 6, 1, 152, 0, 0)
        struct.pack_into('<II16sQQQQIIII', raw, 32, 0x19, 152, b'__TEXT', 0, 4096, 0, 4096, 5, 5, 1, 0)
        struct.pack_into('<16s16sQQIIIIIIII', raw, 104, b'__text', b'__TEXT', 1024, 16, 1024, 4, 0, 0, 0x80000400, 0, 0, 0)
        with tempfile.TemporaryDirectory() as td:
            p0, p1, p2 = Path(td) / 'd0', Path(td) / 'd1', Path(td) / 'd2'
            p0.write_bytes(raw)
            ADD_WEAK['main'](str(p0), str(p1), '/usr/lib/libmetalold-selectors.dylib')
            ADD_WEAK['main'](str(p1), str(p2), '/usr/lib/libmetal-framebuffer.dylib')
            out = p2.read_bytes()
            self.assertIn(b'/usr/lib/libmetalold-selectors.dylib\0', out)
            self.assertIn(b'/usr/lib/libmetal-framebuffer.dylib\0', out)
        spec = json.loads((PATCH / 'edits/driver.json').read_text())
        self.assertEqual(len(spec['edits']), 2)


if __name__ == '__main__':
    unittest.main()
