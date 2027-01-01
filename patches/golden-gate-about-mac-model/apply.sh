#!/bin/sh
# golden-gate-about-mac-model (post, Data volume): populate user com.apple.SystemProfiler
# model size and year subtitle at login for About This Mac and System Settings.
set -eu
D="${DATA:-${1:-}}"
if [ -z "$D" ] || [ "$D" = "/" ]; then
    echo "ERROR: refusing invalid Data mount: $D" >&2
    exit 1
fi
H="${P:-$(cd "$(dirname "$0")" && pwd)}"
LA_DIR="$D/Library/LaunchAgents"
if [ "${HAO_TEST_NONROOT:-}" = "1" ]; then
    install -d -m 755 "$LA_DIR"
    install -m 644 "$H/src/local.hao.about-mac-model.plist" "$LA_DIR/local.hao.about-mac-model.plist"
else
    install -d -o root -g wheel -m 755 "$LA_DIR"
    install -o root -g wheel -m 644 "$H/src/local.hao.about-mac-model.plist" "$LA_DIR/local.hao.about-mac-model.plist"
fi
plutil -lint "$LA_DIR/local.hao.about-mac-model.plist" >/dev/null
