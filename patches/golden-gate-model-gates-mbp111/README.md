# golden-gate-model-gates-mbp111

Takes `MacBookPro11,1` off macOS 27's unsupported-model lists for Sidecar, AirPlay to Mac, and Continuity Camera (pack `mbp111`), matching the target platform data in `pipeline/targets/mbp111.json` (`"model_gates": {"renamed": "NacBookPro11,1"}`).

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-model-gates-mbp111/tests`

## Validation

Validated on physical `MacBookPro11,1` (`Mac-189A3D4F975D5FFC`, Core i5-4258U, Intel Iris 5100, `26B131` with `25G342` donor, 2026-12-31, commit `cffff9df`): cryptex build renames `MacBookPro11,1` in Sidecar, AirPlay to Mac, and Continuity Camera unsupported-model tables and boots cleanly to desktop.

## Revisions
- r1 2026-12-31 Declare MacBookPro11,1 -> NacBookPro11,1 unsupported-model list edits for 26B131.
