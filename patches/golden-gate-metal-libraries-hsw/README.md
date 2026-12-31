# golden-gate-metal-libraries-hsw

Haswell (`intel-hsw` variant of `golden-gate-metal-libraries` in pack `metal-3802`): installs the 11 repaired Golden Gate framework `*.metallib` libraries alongside Haswell's Monterey `12.5` extended `runtime.igil64.split` and repaired `AppleIntelHD5000GraphicsGLDriver.bundle/Contents/MacOS/iCBE.dylib`.

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-metal-libraries-hsw/tests`

## Validation

NEEDS VALIDATION: Haswell 12.5 `runtime.igil64.split` (4,357 symbols + SIMD/quad additions) and `iCBE.dylib` (`Convert_ACTIVE_CHANNEL_MASK` repair) built and verified offline; hardware boot pending.

## Revisions
- r1 2026-12-31 Initial `intel-hsw` variant of `golden-gate-metal-libraries` targeting Haswell 12.5 `iCBE.dylib` and `runtime.igil64.split`.
