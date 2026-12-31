#!/bin/sh
# golden-gate-vfs-fat-mounts (post, Data volume): route FAT32 and ExFAT mounts through
# in-kernel msdosfs.kext and exfat.kext instead of fskitd/LiveFS LIFSv2.
set -eu
FF_DIR="$DATA/Library/Preferences/FeatureFlags/Domain"
SC_DIR="$DATA/Library/Preferences/SystemConfiguration"
install -d -o root -g wheel -m 755 "$FF_DIR" "$SC_DIR"
install -o root -g wheel -m 644 "$P/src/DiskArbitration.plist" "$FF_DIR/DiskArbitration.plist"
install -o root -g wheel -m 644 "$P/src/FSKit.plist" "$FF_DIR/FSKit.plist"
install -o root -g wheel -m 644 "$P/src/com.apple.DiskArbitration.diskarbitrationd.plist" "$SC_DIR/com.apple.DiskArbitration.diskarbitrationd.plist"
plutil -lint "$FF_DIR/DiskArbitration.plist" "$FF_DIR/FSKit.plist" "$SC_DIR/com.apple.DiskArbitration.diskarbitrationd.plist"
