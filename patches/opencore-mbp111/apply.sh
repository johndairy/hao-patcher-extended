#!/bin/sh
set -eu
PY=${OCLP_PYTHON:-python3}
"$PY" -I "$P/src/early_kexts.py" "$SYS" "$ESP" "$P/src/early-kexts.txt"
"$PY" -I "$P/src/mbp111_efi.py" "$ESP" "${OCLP:-}"
plutil -lint "$ESP/EFI/OC/config.plist"
