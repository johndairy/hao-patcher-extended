#!/bin/sh
# opencore-mbp81 (post, right before golden-gate-nonmetal-accel-fix and hao-opencore):
# MacBookPro8,1 early Sandy Bridge display/network kexts and Darwin 27.2 <4GB DMA / USB topcase patches.
set -eu
PY=${OCLP_PYTHON:-python3}
"$PY" -I "$P/src/early_kexts.py" "$SYS" "$ESP" "$P/src/early-kexts.txt"
"$PY" -I "$P/src/mbp81_kernel_patches.py" "$ESP"
plutil -lint "$ESP/EFI/OC/config.plist"
