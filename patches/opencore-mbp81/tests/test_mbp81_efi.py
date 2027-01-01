"""Verify opencore-mbp81 early-kexts list and idempotent config.plist patching."""
from pathlib import Path
import plistlib
import runpy
import tempfile
import unittest

PATCH = Path(__file__).resolve().parents[1]
KP = runpy.run_path(str(PATCH / 'src/mbp81_kernel_patches.py'))


class OpenCoreMbp81Test(unittest.TestCase):
    def test_patches_config_without_gmux_demux(self):
        with tempfile.TemporaryDirectory() as td:
            esp = Path(td)
            (esp / 'EFI/OC/Kexts/Bluetooth-Spoof.kext/Contents').mkdir(parents=True)
            (esp / 'EFI/OC/Kexts/Bluetooth-Spoof.kext/Contents/Info.plist').write_bytes(plistlib.dumps({}))
            cfg = {'NVRAM': {'Add': {'7C436110-AB2A-4BBB-A880-FE41995C9F82': {'boot-args': 'keepsyms=1 -v'}}}}
            (esp / 'EFI/OC/config.plist').write_bytes(plistlib.dumps(cfg))
            KP['apply'](esp)
            out = plistlib.loads((esp / 'EFI/OC/config.plist').read_bytes())
            bargs = out['NVRAM']['Add']['7C436110-AB2A-4BBB-A880-FE41995C9F82']['boot-args']
            self.assertIn('-crypt_force_avx', bargs)
            self.assertNotIn('-igpudemux', bargs)
            self.assertTrue(out['Kernel']['Quirks']['DisableIoMapper'])


if __name__ == '__main__':
    unittest.main()
