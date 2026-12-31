#!/usr/bin/env bash
# Load the external RTL8188FTV/RTL8188FU (0bda:f179) adapter on a NetHunter
# chroot. Run as root inside the chroot or on the device.
set -euo pipefail
BASE="${BASE:-/sdcard/Stryker}"
CHROOT="${CHROOT:-/data/local/stryker/release}"
mkdir -p /lib/firmware/rtlwifi
cp -f "$BASE"/firmware/rtlwifi/*.bin /lib/firmware/rtlwifi/ 2>/dev/null || true
# also sync into the Stryker chroot if present
if [ -d "$CHROOT" ]; then
  mkdir -p "$CHROOT/lib/firmware/rtlwifi"
  cp -f "$BASE"/firmware/rtlwifi/*.bin "$CHROOT/lib/firmware/rtlwifi/" 2>/dev/null || true
fi
MODULE_DIR="$BASE/drivers"
if [ ! -d "$MODULE_DIR" ] && [ -d "$CHROOT/lib/modules" ]; then
  KREL="$(uname -r)"
  MODULE_DIR="$CHROOT/lib/modules/$KREL/extra"
fi
if ! lsmod 2>/dev/null | grep -q '^mac80211 '; then
  insmod "$MODULE_DIR/mac80211.ko"
fi
if ! lsmod 2>/dev/null | grep -q '^rtl8xxxu '; then
  insmod "$MODULE_DIR/rtl8xxxu.ko"
fi
echo "Loaded. Interfaces:"
iw dev 2>/dev/null | grep -E 'Interface|type' || true
