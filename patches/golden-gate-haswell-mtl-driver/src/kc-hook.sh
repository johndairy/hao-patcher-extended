#!/bin/sh
# golden-gate-haswell-mtl-driver (kc-hook): attach libmetalold-selectors.dylib and libmetal-framebuffer.dylib
# as weak load commands on OCLP's Haswell 12.5 AppleIntelHD5000GraphicsMTLDriver.
set -eu
S=${1:?System mount}; H=$(cd "$(dirname "$0")" && pwd)
DRIVER="$S/System/Library/Extensions/AppleIntelHD5000GraphicsMTLDriver.bundle/Contents/MacOS/AppleIntelHD5000GraphicsMTLDriver"
SEL_DYLIB="$S/usr/lib/libmetalold-selectors.dylib"
FB_DYLIB="$S/usr/lib/libmetal-framebuffer.dylib"
W=$(mktemp -d /private/var/tmp/haswell-mtl-driver.XXXXXX)
"${OCLP_PYTHON:?}" -I "$H/add_weak_dylib.py" "$DRIVER" "$W/driver1" /usr/lib/libmetalold-selectors.dylib
"${OCLP_PYTHON:?}" -I "$H/add_weak_dylib.py" "$W/driver1" "$W/driver" /usr/lib/libmetal-framebuffer.dylib
codesign -f -s - -i AppleIntelHD5000GraphicsMTLDriver "$W/driver"
install -d -m 755 "$S/usr/lib"
chflags noschg,nouchg,norestricted "$DRIVER" 2>/dev/null || true
put() { rm -f "$3"; install -o root -g wheel -m "$1" "$2" "$3"; chflags restricted "$3"; }
put 755 "$H/inputs/metalold_selectors/libmetalold-selectors.dylib" "$SEL_DYLIB"
put 755 "$H/inputs/metal_framebuffer_3802/libmetal-framebuffer.dylib" "$FB_DYLIB"
put 755 "$W/driver" "$DRIVER"
rm -rf "$W"
shasum -a 256 "$SEL_DYLIB" "$FB_DYLIB" "$DRIVER"
