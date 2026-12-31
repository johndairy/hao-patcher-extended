# golden-gate-model-gates-mbp111

Takes `MacBookPro11,1` off macOS 27's unsupported-model lists for Sidecar, AirPlay to Mac, and Continuity Camera (pack `mbp111`), matching the target platform data in `pipeline/targets/mbp111.json` (`"model_gates": {"renamed": "NacBookPro11,1"}`).

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-model-gates-mbp111/tests`

## Validation

NEEDS VALIDATION: Sites verified against the 26B131 RosettaOS x86_64 shared cache; physical MacBookPro11,1 boot pending.

## Revisions
- r1 2026-12-31 Declare MacBookPro11,1 -> NacBookPro11,1 unsupported-model list edits for 26B131.
