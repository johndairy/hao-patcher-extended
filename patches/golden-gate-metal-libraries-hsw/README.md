# golden-gate-metal-libraries-hsw

Haswell (`intel-hsw` variant of `golden-gate-metal-libraries` in pack `metal-3802`): installs the 11 repaired Golden Gate framework `*.metallib` libraries alongside Haswell's Monterey `12.5` extended `runtime.igil64.split` and repaired `AppleIntelHD5000GraphicsGLDriver.bundle/Contents/MacOS/iCBE.dylib`.

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-metal-libraries-hsw/tests`

## Validation

Validated on physical `MacBookPro11,1` (`Mac-189A3D4F975D5FFC`, Core i5-4258U, Intel Iris 5100, `26B131` with `25G342` donor, 2026-12-31, commit `cffff9df`): repaired `26B131` `.metallib` shaders, Haswell quad/simd `runtime.igil64.split`, and `iCBE.dylib` render Setup Assistant and the macOS 27 desktop.

## Revisions
- r1 2026-12-31 Initial `intel-hsw` variant of `golden-gate-metal-libraries` targeting Haswell 12.5 `iCBE.dylib` and `runtime.igil64.split`.
