#!/bin/sh
# golden-gate-metal-libraries-hsw: install repaired 26B131 metallibs and Haswell 12.5 split runtime + iCBE.dylib.
set -eu
SYS=$1
"${OCLP_PYTHON:?}" -I "$(dirname "$0")/install_libraries.py" "$SYS" "$(dirname "$0")/inputs/metallib_repairs_golden_gate"
RUNTIME="$(dirname "$0")/inputs/metal_quad_runtime_haswell"
relative=System/Library/Extensions/AppleIntelGraphicsShared.bundle/Contents/Resources/runtime.igil64.split
install -d -m 755 "$(dirname "$SYS/$relative")"
install -o 0 -g 0 -m 644 "$RUNTIME/$relative" "$SYS/$relative"
echo "golden-gate-metal-libraries-hsw: installed /$relative"
relative=System/Library/Extensions/AppleIntelHD5000GraphicsGLDriver.bundle/Contents/MacOS/iCBE.dylib
install -d -m 755 "$(dirname "$SYS/$relative")"
install -o 0 -g 0 -m 755 "$RUNTIME/$relative" "$SYS/$relative"
echo "golden-gate-metal-libraries-hsw: installed /$relative"
