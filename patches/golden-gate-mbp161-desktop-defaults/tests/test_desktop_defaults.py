"""Unit tests for golden-gate-mbp161-desktop-defaults."""
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest

PATCH = Path(__file__).resolve().parents[1]


class DesktopDefaultsTest(unittest.TestCase):
    def test_launchd_plists(self):
        gpu_pl = plistlib.loads((PATCH / "src/local.hao.mbp161-gpuswitch.plist").read_bytes())
        self.assertEqual(gpu_pl["Label"], "local.hao.mbp161-gpuswitch")
        cmd = gpu_pl["ProgramArguments"][2]
        self.assertIn("/Library/Preferences/com.apple.PowerManagement.plist", cmd)
        self.assertNotIn("SystemConfiguration/com.apple.PowerManagement.plist", cmd)
        self.assertNotIn("kickstart", cmd)
        self.assertNotIn("WindowServer", cmd)
        self.assertIn("_NSSolariumEnabled", cmd)

        usr_pl = plistlib.loads((PATCH / "src/local.hao.mbp161-user-defaults.plist").read_bytes())
        self.assertEqual(usr_pl["Label"], "local.hao.mbp161-user-defaults")
        code = usr_pl["ProgramArguments"][4]
        self.assertIn("_hao_fix_wallpaper_index", code)
        self.assertIn("_hao_seed_user_lockscreen_defaults", code)
        self.assertNotIn("SystemProfiler", code)

    def test_apply_sh_stages_dgpu_and_igpu_modes(self):
        for mode, want_sw in (("auto", 2), ("", 2), ("dgpu", 1), ("igpu", 0)):
            with tempfile.TemporaryDirectory(prefix=f"mbp161-dd-{mode}-") as td:
                dat_d = Path(td) / "data"
                dat_d.mkdir()
                env = dict(os.environ, DATA=str(dat_d), HAO_GPU_MODE=mode)
                if os.geteuid() != 0:
                    env["HAO_TEST_NONROOT"] = "1"
                subprocess.run(["sh", str(PATCH / "apply.sh"), str(dat_d)], env=env, check=True)
                self.assertTrue((dat_d / "Library/LaunchAgents/local.hao.mbp161-user-defaults.plist").is_file())
                for rel in (
                    "Library/Preferences/com.apple.loginwindow.plist",
                    "Library/Preferences/com.apple.SecurityAgent.plist",
                    "private/var/root/Library/Preferences/com.apple.loginwindow.plist",
                    "private/var/root/Library/Preferences/com.apple.SecurityAgent.plist",
                ):
                    pl = plistlib.loads((dat_d / rel).read_bytes())
                    self.assertIs(pl["_NSSolariumEnabled"], False)
                    self.assertIs(pl["NSSolariumEnabled"], False)
                pm = plistlib.loads((dat_d / "Library/Preferences/com.apple.PowerManagement.plist").read_bytes())
                self.assertEqual(pm["AC Power"]["GPUSwitch"], want_sw)
                self.assertEqual(pm["Battery Power"]["GPUSwitch"], want_sw)


if __name__ == "__main__":
    unittest.main()
