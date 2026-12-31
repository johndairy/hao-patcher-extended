# golden-gate-haswell-mtl-driver

Installs `/usr/lib/libmetalold-selectors.dylib` and `/usr/lib/libmetal-framebuffer.dylib` and attaches both as `LC_LOAD_WEAK_DYLIB` dependencies in the 12,368-byte zeroed header padding of OCLP's Haswell `12.5` `AppleIntelHD5000GraphicsMTLDriver` (pack `intel-haswell`).

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-haswell-mtl-driver/tests`

## Validation

NEEDS VALIDATION: Verified Mach-O edit and ad-hoc signature against PatcherSupportPkg 2.0.5 `AppleIntelHD5000GraphicsMTLDriver` (`357c4de2...`); hardware boot on MacBookPro11,1 pending.

## Revisions
- r1 2026-12-31 Attach `libmetalold-selectors.dylib` and `libmetal-framebuffer.dylib` to `AppleIntelHD5000GraphicsMTLDriver`.
