#!/usr/bin/env bash
# Set up the StrykerOSS chroot with the external adapter driver, firmware,
# and the internal monitor overlay. Run on the device (as root).
set -euo pipefail
STRYKER_DIR="${STRYKER_DIR:-/sdcard/Stryker}"
STRYKER_CHROOT="${STRYKER_CHROOT:-/data/local/stryker/release}"
KREL="$(uname -r)"
mkdir -p "$STRYKER_DIR/drivers" "$STRYKER_DIR/firmware/rtlwifi"
# drivers
cp -f /sdcard/rtl8xxxu.ko "$STRYKER_DIR/drivers/" 2>/dev/null || true
cp -f /tmp/modinfo/mac80211.ko "$STRYKER_DIR/drivers/" 2>/dev/null || true
# firmware
cp -f /lib/firmware/rtlwifi/*.bin "$STRYKER_DIR/firmware/rtlwifi/" 2>/dev/null || true
# internal monitor overlay
cp -f /root/Sapphire/config/WCNSS_qcom_cfg.ini "$STRYKER_DIR/" 2>/dev/null || true
# also place files where StrykerOSS looks inside its chroot
if [ -d "$STRYKER_CHROOT" ]; then
  mkdir -p "$STRYKER_CHROOT/lib/modules/$KREL/extra" "$STRYKER_CHROOT/lib/firmware/rtlwifi"
  cp -f "$STRYKER_DIR"/drivers/*.ko "$STRYKER_CHROOT/lib/modules/$KREL/extra/" 2>/dev/null || true
  cp -f "$STRYKER_DIR"/firmware/rtlwifi/*.bin "$STRYKER_CHROOT/lib/firmware/rtlwifi/" 2>/dev/null || true
fi
echo "StrykerOSS setup done at $STRYKER_DIR (chroot: $STRYKER_CHROOT)"
