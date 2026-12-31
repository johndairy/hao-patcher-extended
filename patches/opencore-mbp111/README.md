# opencore-mbp111

MacBookPro11,1 OpenCore EFI early-kext check (pack `mbp111`), applied right before `hao-opencore`: ensures `AppleIntelFramebufferAzul.kext` and `AppleIntelHD5000Graphics.kext` are available in either the linked kernel collections or `EFI/OC/Kexts`.

## Verify

- `python3.14 -I -B -m unittest discover -s patches/opencore-mbp111/tests`
- `plutil -lint EFI/OC/config.plist` succeeds.

## Validation

NEEDS VALIDATION: Base OpenCore 1.0.5 EFI verified via `pipeline/stages/build-efi.py`; physical MacBookPro11,1 boot pending.

## Revisions
- r1 2026-12-31 Initial MacBookPro11,1 OpenCore early-kext recipe for 26B131.
