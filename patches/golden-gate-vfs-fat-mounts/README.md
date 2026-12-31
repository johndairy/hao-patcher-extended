# golden-gate-vfs-fat-mounts

Routes FAT12/FAT16/FAT32 (`msdos.fs`, including `EFI` and `HAOBOOT` partitions) and ExFAT (`exfat.fs`) mounts through the Darwin 27 in-kernel VFS extensions (`msdosfs.kext` and `exfat.kext`) instead of macOS 27's userspace FSKit / LiveFS (`LIFSv2`) path.

## Why

Intel Golden Gate images link Tahoe 26's `com.apple.filesystems.lifs` (`LIFSv1` ABI), whereas macOS 27's `/usr/libexec/fskitd` mounts `UserFS` and FSKit volumes over `LIFSv2`. By default on 26B131:

1. `diskarbitrationd` checks `_os_feature_enabled_impl("FSKit", "msdosUseFSKitModule")` and `_os_feature_enabled_impl("DiskArbitration", "FSKitModulesProbe")`, skipping `msdos.fs` and `exfat.fs` in favor of `com.apple.fskit.msdos.appex` / `com.apple.fskit.exfat.appex`.
2. Even with those feature flags disabled, `msdos.fs` and `exfat.fs` declare `FSImplementation = ["UserFS", "kext"]`, causing `diskarbitrationd` to select `UserFS` (`+[FSKitDiskArbHelper DAMountUserFSVolume:...]` -> `fskitd` `LIFSv2`) unless `DAMountMethod` is set to `"kext"` in `/Library/Preferences/SystemConfiguration/com.apple.DiskArbitration.diskarbitrationd.plist`.

Disabling both FSKit feature-flag pairs and setting `DAMountMethod = "kext"` (with `DAEnableUserFSMount* = false`) routes all internal, external, and removable FAT/ExFAT mounts directly to `/sbin/mount_msdos` (`msdosfs.kext`) and `/sbin/mount_exfat` (`exfat.kext`).

## Verify

- `python3.14 -I -B -m unittest discover -s patches/golden-gate-vfs-fat-mounts/tests`
- On a booted Mac: `plutil -lint /Library/Preferences/FeatureFlags/Domain/DiskArbitration.plist /Library/Preferences/FeatureFlags/Domain/FSKit.plist /Library/Preferences/SystemConfiguration/com.apple.DiskArbitration.diskarbitrationd.plist` succeeds.
- `sudo diskutil mount disk0s1` mounts `/Volumes/EFI` in under 1 s with `com.apple.filesystems.msdosfs` loaded and unmounts cleanly.

## Validation

Laptop 2026-12-30, a MacBookPro16,1 running 26B131 with 25G342 donors: after installing the three Data-volume plists and rebooting, `_os_feature_enabled_impl` reported `False` for `FSKitModulesProbe`, `enableFSKitModules`, `msdosUseFSKitModule`, and `apfsUseFSKitModule`; a connected USB installer stick's FAT32 `HAOBOOT` partition auto-mounted cleanly at boot via `msdos`, and `diskutil mount disk0s1` mounted `/Volumes/EFI` in 0.48 s via `com.apple.filesystems.msdosfs` (1.10) and unmounted with exit 0.

## Revisions
- r1 2026-12-30 Initial base-pack Data-volume FeatureFlags and DiskArbitration `DAMountMethod=kext` configuration for VFS FAT32/ExFAT mounts.
