#!/bin/sh
# opencore-mbp111 (post, right before hao-opencore): MacBookPro11,1 early Haswell display kext check.
set -eu
PY=${OCLP_PYTHON:-python3}
"$PY" -I "$P/src/early_kexts.py" "$SYS" "$ESP" "$P/src/early-kexts.txt"
plutil -lint "$ESP/EFI/OC/config.plist"
