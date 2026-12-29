# golden-gate-mbp161-drivers

Installs Tahoe 25G342 Navi 14, Coffee Lake UHD 630, MultitouchHID, and T2 BridgeAudio userspace bundles and speaker DSP database/tuning plists for `MacBookPro16,1`.

## Verify

- `ls -ld /System/Library/Extensions/AMDRadeonX6000MTLDriver.bundle /System/Library/Extensions/AMDRadeonX6000Shared.bundle /System/Library/Extensions/AppleIntelKBLGraphicsMTLDriver.bundle` confirms Navi 14 and UHD 630 bundles are installed.
- `ls -l /System/Library/Audio/Tunings/DeviceDSPDatabase.plist /System/Library/Audio/Tunings/Mac-E1008331FDC96864/ADM/config.plist` confirms T2 6-speaker DSP database and ADM config are installed.
- `codesign --verify --verbose=1` passes on the installed Tahoe 25G342 userspace graphics, MultitouchHID, and BridgeAudio bundles.

## Validation

Validated on physical `MacBookPro16,1` (2026-12-28 clean USB build & install): Boot-tested on physical `MacBookPro16,1` (`Mac-E1008331FDC96864`, Core i9-9980HK, UHD 630 + Radeon Pro 5500M, `26B131` with `25G342` donor, 2026-12-28): boots cleanly to the desktop with full dual-GPU Metal acceleration (both UHD 630 and discrete Radeon Pro 5500M Liquid Glass), all 6 internal T2 speakers with 2-to-6 woofer/tweeter crossover and cabinet EQ (`BridgeAudioSP.driver` + `AudioDSP.component`), Force Touch trackpad, Touch Bar, `BCM4364` (`en0`) Wi-Fi scanning/association and Control Center menu bar item, and `MacBook Pro (16-inch, 2019)` in About This Mac; end-to-end fresh image rebuild validation pending.

## Revisions

- r2 2026-12-28 Add 27 missing Tahoe 25G342 `/System/Library/Audio/Tunings/` files (`DeviceDSPDatabase.plist`, `Mac-E1008331FDC96864/ADM/config.plist`, `CFG19152` spatializer preset, and `Generic/ADM` + `Generic/AU` presets) without overwriting Golden Gate's updated `26B131` `.dspg` graphs, restoring full 6-speaker T2 crossover and acoustic tuning; fix `make` to create `payload/` unconditionally on fresh output directories.
- r1 2026-12-21 Staged Tahoe 25G342 Navi 14, Intel UHD 630, MultitouchHID, and BridgeAudio userspace bundles for MacBookPro16,1; full graphical boot validation pending.
