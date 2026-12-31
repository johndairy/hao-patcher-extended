"""Verify golden-gate-vfs-fat-mounts plist payloads and patch.json declarations."""
import json
from pathlib import Path
import plistlib
import subprocess
import unittest

PATCH = Path(__file__).resolve().parents[1]


class VfsFatMountsTests(unittest.TestCase):
    def test_declared_files_match_src_plists(self):
        meta = json.loads((PATCH / 'patch.json').read_text())
        paths = [f['path'] for f in meta['files']]
        self.assertEqual(paths, [
            'Library/Preferences/FeatureFlags/Domain/DiskArbitration.plist',
            'Library/Preferences/FeatureFlags/Domain/FSKit.plist',
            'Library/Preferences/SystemConfiguration/com.apple.DiskArbitration.diskarbitrationd.plist',
        ])
        da_ff = plistlib.loads((PATCH / 'src/DiskArbitration.plist').read_bytes())
        self.assertEqual(da_ff, {'FSKitModulesProbe': {'Enabled': False}, 'enableFSKitModules': {'Enabled': False}})
        fs_ff = plistlib.loads((PATCH / 'src/FSKit.plist').read_bytes())
        self.assertEqual(fs_ff, {'apfsUseFSKitModule': {'Enabled': False}, 'msdosUseFSKitModule': {'Enabled': False}})
        sc = plistlib.loads((PATCH / 'src/com.apple.DiskArbitration.diskarbitrationd.plist').read_bytes())
        self.assertEqual(sc['DAMountMethod'], 'kext')
        for k in ('DAEnableUserFSMountExternal', 'DAEnableUserFSMountInternal', 'DAEnableUserFSMountRemovable'):
            self.assertIs(sc[k], False)
        for p in (PATCH / 'src').glob('*.plist'):
            subprocess.run(['/usr/bin/plutil', '-lint', str(p)], check=True, capture_output=True)


if __name__ == '__main__':
    unittest.main()
