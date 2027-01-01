# opencore-mbp81

MacBookPro8,1 (13-inch, Early/Late 2011) OpenCore EFI adjustments applied before `hao-opencore` (pack `mbp81`):

1. Ensures early Sandy Bridge HD 3000 (`AppleIntelSNBGraphicsFB`, `AppleIntelHD3000Graphics`) and `AppleBCM5701Ethernet` kexts are present.
2. Adds the Darwin 27.2+ XNU `_IOKernelAllocateWithPhysicalRestrict` `<4 GB` physical DMA patch for >4 GB RAM configurations, `IOHIDFamily` topcase termination guard, Sandy Bridge quirks (`DisableIoMapper`, `ReleaseUsbOwnership`, `DisableWatchDog`), `-crypt_force_avx -no_compat_check dart=0`, `brcmfx-country=US`, and `BRCM2070` Bluetooth HID proxy blocks.

## Verify

- `python3.14 -I -B -m unittest discover -s patches/opencore-mbp81/tests`
- `plutil -lint EFI/OC/config.plist` succeeds.

## Validation

Validated on physical `MacBookPro8,1` (`Mac-94245B3640C91C81`, Sandy Bridge Intel HD Graphics 3000, `26B131` with `25G342` donor, 2027-01-01, commit `d04f9698`): USB installer booted Tahoe Recovery over USB 2.0, completed `/Volumes/HAO/install` onto the internal SATA SSD, and booted macOS 27.2.1 to the desktop with Single-Link `1280x800` LVDS OpenGL acceleration (Wi-Fi untested; no Airport card installed in test unit).

## Revisions
- r1 2026-12-31 Initial MacBookPro8,1 Sandy Bridge HD 3000 OpenCore recipe for 26B131.
