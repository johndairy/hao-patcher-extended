"""Unit tests for golden-gate-about-mac-model."""
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest

PATCH = Path(__file__).resolve().parents[1]


class AboutMacModelTest(unittest.TestCase):
    def test_resolver_covers_supported_intel_macs_and_fallback(self):
        pl = plistlib.loads((PATCH / "src/local.hao.about-mac-model.plist").read_bytes())
        self.assertEqual(pl["Label"], "local.hao.about-mac-model")
        self.assertIs(pl["RunAtLoad"], True)
        code = pl["ProgramArguments"][4].split("if __name__ ==")[0]
        ns = {}
        exec(compile(code, "<about_mac_model>", "exec"), ns)
        resolve = ns["resolve_name"]
        self.assertEqual(resolve("MacBookPro8,1", "Intel(R) Core(TM) i5-2415M"), "MacBook Pro (13-inch, Early 2011)")
        self.assertEqual(resolve("MacBookPro8,1", "Intel(R) Core(TM) i5-2435M"), "MacBook Pro (13-inch, Late 2011)")
        self.assertEqual(resolve("MacBookPro8,2", "Intel(R) Core(TM) i7-2635QM"), "MacBook Pro (15-inch, Early 2011)")
        self.assertEqual(resolve("MacBookPro9,2", "Intel(R) Core(TM) i5-3210M"), "MacBook Pro (13-inch, Mid 2012)")
        self.assertEqual(resolve("MacBookPro11,1", "Intel(R) Core(TM) i5-4258U"), "MacBook Pro (Retina, 13-inch, Late 2013)")
        self.assertEqual(resolve("MacBookPro11,1", "Intel(R) Core(TM) i5-4278U"), "MacBook Pro (Retina, 13-inch, Mid 2014)")
        self.assertEqual(resolve("MacBookPro16,1", "Intel(R) Core(TM) i9-9980HK"), "MacBook Pro (16-inch, 2019)")
        self.assertEqual(resolve("iMac20,1", "Intel(R) Core(TM) i7-10700K"), "iMac (Retina 5K, 27-inch, 2020)")
        with tempfile.NamedTemporaryFile('wb', suffix='.plist', delete=False) as tf:
            tf.write(plistlib.dumps({
                "Xserve3,1": {"architecture": "x86_64", "_LOCALIZABLE_": {"model": "Xserve", "marketingModel": "Xserve (Early 2009)"}},
                "Mac15,6": {"architecture": "arm64", "_LOCALIZABLE_": {"model": "MacBook Pro", "marketingModel": "MacBook Pro (14-inch, Nov 2023)"}},
            }))
            sim_p = Path(tf.name)
        try:
            self.assertEqual(resolve("Xserve3,1", "", sim_p), "Xserve (Early 2009)")
            self.assertIsNone(resolve("Mac15,6", "", sim_p))
        finally:
            sim_p.unlink(missing_ok=True)

    def test_apply_sh_installs_launch_agent(self):
        with tempfile.TemporaryDirectory(prefix='about-mac-') as td:
            dat = Path(td) / 'data'
            dat.mkdir()
            env = dict(os.environ, DATA=str(dat), P=str(PATCH))
            if os.geteuid() != 0:
                env["HAO_TEST_NONROOT"] = "1"
            subprocess.run(["sh", "-eu", str(PATCH / "apply.sh")], env=env, check=True)
            out = dat / "Library/LaunchAgents/local.hao.about-mac-model.plist"
            self.assertTrue(out.is_file())
            self.assertEqual(plistlib.loads(out.read_bytes())["Label"], "local.hao.about-mac-model")


if __name__ == "__main__":
    unittest.main()
