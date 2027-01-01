# golden-gate-about-mac-model

Populates the user `com.apple.SystemProfiler` model-year cache at login across Intel Macs on macOS 27 (pack `base`, stage `post`).

## What it changes (Data volume)

- `Library/LaunchAgents/local.hao.about-mac-model.plist` (`root:wheel 0644`): runs at user login using `/usr/local/lib/hao/python/bin/python3` (`hao-command`) to populate `com.apple.SystemProfiler` (`cachedSerial`, `CPU Names`, and `ModelNames`) keyed by `ASI_CopyMachineConfigurationCode()` and serial suffix, restoring the size and year subtitle in **About This Mac** and **System Settings -> General -> About** across 2008-2020 Intel Macs (with `SIMachineAttributes.plist` fallback for unlisted `x86_64` models).

## Verify

```sh
python3 -I -B -m unittest discover -s patches/golden-gate-about-mac-model/tests
```

## Validation

Validated on physical `MacBookPro16,1` (`26B131`, donor `25G342`, 2026-12-28): `com.apple.SystemProfiler` (`CPU Names` and `ModelNames`) populates at login for configuration code `MD6R` and **About This Mac** / **System Settings** display `16-inch, 2019`.

## Revisions

- r1 2026-12-31 Promote and expand `local.hao.about-mac-model.plist` from `golden-gate-mbp161-desktop-defaults` into `pack: base` covering 2008-2020 Intel Macs with multi-year CPU disambiguation and `SIMachineAttributes.plist` fallback.
