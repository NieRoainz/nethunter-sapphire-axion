#!/usr/bin/env bash
# Load the external RTL8188FTV/RTL8188FU (0bda:f179) adapter on a NetHunter
# chroot. Run as root inside the chroot or on the device.
set -euo pipefail
BASE="${BASE:-/sdcard/Stryker}"
mkdir -p /lib/firmware/rtlwifi
cp -f "$BASE"/firmware/rtlwifi/*.bin /lib/firmware/rtlwifi/ 2>/dev/null || true
if ! lsmod 2>/dev/null | grep -q '^mac80211 '; then
  insmod "$BASE/drivers/mac80211.ko"
fi
if ! lsmod 2>/dev/null | grep -q '^rtl8xxxu '; then
  insmod "$BASE/drivers/rtl8xxxu.ko"
fi
echo "Loaded. Interfaces:"
iw dev 2>/dev/null | grep -E 'Interface|type' || true
