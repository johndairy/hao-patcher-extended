# golden-gate-haswell-mtl-driver

Installs `/usr/lib/libmetalold-selectors.dylib` and `/usr/lib/libmetal-framebuffer.dylib` and attaches both as `LC_LOAD_WEAK_DYLIB` dependencies in the 12,368-byte zeroed header padding of OCLP's Haswell `12.5` `AppleIntelHD5000GraphicsMTLDriver` (pack `intel-haswell`).

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-haswell-mtl-driver/tests`

## Validation

Validated on physical `MacBookPro11,1` (`Mac-189A3D4F975D5FFC`, Core i5-4258U, Intel Iris 5100, `26B131` with `25G342` donor, 2026-12-31, commit `cffff9df`): `AppleIntelHD5000GraphicsMTLDriver` loads `libmetalold-selectors.dylib` and `libmetal-framebuffer.dylib` with accelerated Metal 3802 compositing.

## Revisions
- r1 2026-12-31 Attach `libmetalold-selectors.dylib` and `libmetal-framebuffer.dylib` to `AppleIntelHD5000GraphicsMTLDriver`.
