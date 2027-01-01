# opencore-mbp81

MacBookPro8,1 (13-inch, Early/Late 2011) OpenCore EFI adjustments applied before `hao-opencore` (pack `mbp81`):

1. Ensures early Sandy Bridge HD 3000 (`AppleIntelSNBGraphicsFB`, `AppleIntelHD3000Graphics`) and `AppleBCM5701Ethernet` kexts are present.
2. Adds the Darwin 27.2+ XNU `_IOKernelAllocateWithPhysicalRestrict` `<4 GB` physical DMA patch for >4 GB RAM configurations, `IOHIDFamily` topcase termination guard, Sandy Bridge quirks (`DisableIoMapper`, `ReleaseUsbOwnership`, `DisableWatchDog`), `-crypt_force_avx -no_compat_check dart=0`, `brcmfx-country=US`, and `BRCM2070` Bluetooth HID proxy blocks.

## Verify

- `python3.14 -I -B -m unittest discover -s patches/opencore-mbp81/tests`
- `plutil -lint EFI/OC/config.plist` succeeds.

## Validation

NEEDS VALIDATION: Base OpenCore 1.0.5 EFI and `config_reasons.py` audit verified offline; physical MacBookPro8,1 boot pending.

## Revisions
- r1 2026-12-31 Initial MacBookPro8,1 Sandy Bridge HD 3000 OpenCore recipe for 26B131.
