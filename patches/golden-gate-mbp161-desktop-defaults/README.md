# golden-gate-mbp161-desktop-defaults

Configures Data-volume power and About This Mac model-subtitle defaults for `MacBookPro16,1` on `26B131` (pack `mbp161`, stage `post`).

## What it changes (Data volume)

- `Library/LaunchDaemons/local.hao.mbp161-gpuswitch.plist` (root 644): runs `pmset -a gpuswitch 2` once on first boot so Automatic Graphics Switching stays active across battery and AC, preventing discrete-only `VectorKit` (`Maps.app`) compositor flicker while leaving `/private/var/db/.hao-mbp161-gpuswitch` so user changes persist.
- `Library/LaunchAgents/local.hao.mbp161-user-defaults.plist` (root 644): seeds user `com.apple.loginwindow` `_NSSolariumEnabled=false` and repairs 0-byte `EncodedOptionValues` in `com.apple.wallpaper/Store/Index.plist` (universal `com.apple.SystemProfiler` model-year population now lives in `golden-gate-about-mac-model` in `pack: base`).

## Verify

```sh
python3 -I -B -m unittest discover -s patches/golden-gate-mbp161-desktop-defaults/tests
```

## Validation

Validated on physical `MacBookPro16,1` (2026-12-28 clean USB build & install): Verified live on `MacBookPro16,1` (`26B131`, donor `25G342`, 2026-12-23): `pmset -g` reports `gpuswitch 2` with stable `Maps.app` rendering, and **About This Mac** displays `MacBook Pro` with subtitle `16-inch, 2019`; full clean-image install validation pending.

## Revisions

- r6 2026-12-31 Split universal `com.apple.SystemProfiler` model-year resolver out into `golden-gate-about-mac-model` (`pack: base`), keeping `MacBookPro16,1` lock-screen Solarium and wallpaper defaults in `local.hao.mbp161-user-defaults.plist`.
- r5 2026-12-29 Default `HAO_GPU_MODE` to `auto` (`GPUSwitch = 2` Automatic Graphics Switching) while supporting `dgpu` (`1`) and `igpu` (`0`), and check `/private/var/db/.hao-mbp161-gpuswitch` so user changes persist across reboots.
- r4 2026-12-26 Remove `WindowServer` `launchctl kickstart` and `_NSGlassEnabled` overrides from `local.hao.mbp161-gpuswitch.plist` and `apply.sh`.
- r3 2026-12-26 Fix `PowerManagement.plist` path, restart `WindowServer` once on first-boot `dgpu` `IGAccelSurface` race, and seed `_NSSolariumEnabled` across `loginwindow` and `SecurityAgent`.
- r2 2026-12-25 Seed exclusive `GPUSwitch` (`HAO_GPU_MODE` `dgpu`/`igpu`) in `PowerManagement.plist`, add `LoginUIKit` Solarium opt-out defaults, and repair 0-byte wallpaper `EncodedOptionValues`.
- r1 2026-12-23 New: one-time `gpuswitch 2` Automatic Graphics Switching default and `com.apple.SystemProfiler` marketing-name LaunchAgent for `MacBookPro16,1`.
