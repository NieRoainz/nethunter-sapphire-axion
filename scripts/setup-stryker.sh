#!/usr/bin/env bash
# Set up the StrykerOSS chroot with the external adapter driver, firmware,
# and the internal monitor overlay. Run on the device (as root).
set -euo pipefail

STRYKER_DIR="${STRYKER_DIR:-/sdcard/Stryker}"
STRYKER_CHROOT="${STRYKER_CHROOT:-/data/local/stryker/release}"
KREL="$(uname -r)"

# Locate the kernel's module tree (Magisk/KernelSU overlay or recovery install).
find_module_tree() {
  for dir in \
    "/system/lib/modules/$KREL" \
    "/lib/modules/$KREL" \
    "/vendor/lib/modules" ; do
    if [ -d "$dir/extra" ] || [ -d "$dir" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
  done
  return 1
}

MOD_TREE="$(find_module_tree || true)"

# Where to find the module files.
RTL_MODULE=""
MAC_MODULE=""
for candidate in \
  "$MOD_TREE/extra/rtl8xxxu.ko" \
  "/system/lib/modules/$KREL/extra/rtl8xxxu.ko" \
  "/lib/modules/$KREL/extra/rtl8xxxu.ko" \
  "$STRYKER_DIR/drivers/rtl8xxxu.ko" \
  "/sdcard/rtl8xxxu.ko" \
  "/sdcard/rtl8188fu.ko" ; do
  if [ -s "$candidate" ]; then
    RTL_MODULE="$candidate"
    break
  fi
done

for candidate in \
  "$MOD_TREE/extra/mac80211.ko" \
  "/system/lib/modules/$KREL/extra/mac80211.ko" \
  "/lib/modules/$KREL/extra/mac80211.ko" \
  "$STRYKER_DIR/drivers/mac80211.ko" ; do
  if [ -s "$candidate" ]; then
    MAC_MODULE="$candidate"
    break
  fi
done

# Fall back to the module in the kernel ZIP if nothing else is available.
if [ -z "$RTL_MODULE" ]; then
  echo "[WARN] rtl8xxxu.ko not found on device; check that the kernel ZIP was installed."
fi

# Prepare the Stryker share directory.
mkdir -p "$STRYKER_DIR/drivers" "$STRYKER_DIR/firmware/rtlwifi"

# Copy drivers from whatever location was found.
if [ -n "$RTL_MODULE" ] && [ "$RTL_MODULE" != "$STRYKER_DIR/drivers/rtl8xxxu.ko" ]; then
  cp -f "$RTL_MODULE" "$STRYKER_DIR/drivers/rtl8xxxu.ko"
  echo "[OK] Copied rtl8xxxu.ko from $RTL_MODULE"
elif [ -n "$RTL_MODULE" ]; then
  echo "[OK] rtl8xxxu.ko already in place at $RTL_MODULE"
fi
if [ -n "$MAC_MODULE" ] && [ "$MAC_MODULE" != "$STRYKER_DIR/drivers/mac80211.ko" ]; then
  cp -f "$MAC_MODULE" "$STRYKER_DIR/drivers/mac80211.ko"
  echo "[OK] Copied mac80211.ko from $MAC_MODULE"
elif [ -n "$MAC_MODULE" ]; then
  echo "[OK] mac80211.ko already in place at $MAC_MODULE"
fi

# Copy firmware from wherever it is available.
FW_COPIED=0
for fw_src in \
  "$MOD_TREE/../etc/firmware/rtlwifi" \
  "/system/lib/modules/$KREL/../etc/firmware/rtlwifi" \
  "/lib/firmware/rtlwifi" \
  "/system/etc/firmware/rtlwifi" \
  "/vendor/firmware/rtlwifi" \
  "/sdcard/Stryker/firmware/rtlwifi" ; do
  if [ -d "$fw_src" ]; then
    cp -f "$fw_src"/*.bin "$STRYKER_DIR/firmware/rtlwifi/" 2>/dev/null || true
    FW_COPIED=1
    echo "[OK] Copied firmware from $fw_src"
    break
  fi
done
# Also try to find firmware anywhere under /lib
if [ "$FW_COPIED" = "0" ]; then
  find /lib /system /vendor -path "*/rtlwifi/rtl8188fufw.bin" 2>/dev/null | head -1 | while read -r fw; do
    cp -f "$(dirname "$fw")"/*.bin "$STRYKER_DIR/firmware/rtlwifi/" 2>/dev/null || true
  done
fi

# Internal monitor overlay.
for cfg_src in \
  /root/Sapphire/config/WCNSS_qcom_cfg.ini \
  /sdcard/Stryker/WCNSS_qcom_cfg.ini \
  /sdcard/WCNSS_qcom_cfg.ini ; do
  if [ -f "$cfg_src" ]; then
    cp -f "$cfg_src" "$STRYKER_DIR/" 2>/dev/null || true
    break
  fi
done

# Populate the StrykerOSS chroot. The chroot rootfs is installed by the app
# (extracted from chroot64-debian.tar.gz); this script must NOT create a
# skeleton directory, otherwise the app's rootfs extraction fails because a
# real 'lib' directory blocks the 'lib -> usr/lib' symlink.
CHROOT_OK=0
if [ -d "$STRYKER_CHROOT" ] && [ -x "$STRYKER_CHROOT/usr/bin/env" -o -x "$STRYKER_CHROOT/bin/bash" ]; then
  CHROOT_OK=1
fi

if [ "$CHROOT_OK" = "1" ]; then
  # Resolve the chroot's module directory whether lib is a symlink or not.
  if [ -d "$STRYKER_CHROOT/usr/lib/modules" ]; then
    CHROOT_MOD="$STRYKER_CHROOT/usr/lib/modules"
  else
    CHROOT_MOD="$STRYKER_CHROOT/lib/modules"
  fi
  mkdir -p "$CHROOT_MOD/$KREL/extra" \
           "$STRYKER_CHROOT/lib/firmware/rtlwifi" \
           "$STRYKER_CHROOT/usr/lib/firmware/rtlwifi" 2>/dev/null || true
  cp -f "$STRYKER_DIR"/drivers/*.ko "$CHROOT_MOD/$KREL/extra/" 2>/dev/null || true
  cp -f "$STRYKER_DIR"/firmware/rtlwifi/*.bin "$STRYKER_CHROOT/usr/lib/firmware/rtlwifi/" 2>/dev/null || true
  cp -f "$STRYKER_DIR"/firmware/rtlwifi/*.bin "$STRYKER_CHROOT/lib/firmware/rtlwifi/" 2>/dev/null || true

  # Copy modules.alias from the kernel tree or extracted ZIP if available.
  for alias_src in \
    "$MOD_TREE/modules.alias" \
    "/system/lib/modules/$KREL/modules.alias" \
    "/lib/modules/$KREL/modules.alias" \
    "/tmp/z2/system/lib/modules/$KREL/modules.alias" \
    "/sdcard/Stryker/modules.alias" ; do
    if [ -f "$alias_src" ]; then
      cp -f "$alias_src" "$CHROOT_MOD/$KREL/modules.alias" 2>/dev/null || true
      echo "[OK] Copied modules.alias from $alias_src"
      break
    fi
  done
  # If no modules.alias was found, generate a minimal one.
  if [ ! -f "$CHROOT_MOD/$KREL/modules.alias" ]; then
    echo "alias usb:v0BDApF179d*dc*dsc*dp*icFFiscFFipFFin* rtl8xxxu" > "$CHROOT_MOD/$KREL/modules.alias"
    echo "[OK] Generated minimal modules.alias"
  fi
  echo "[OK] StrykerOSS chroot populated at $STRYKER_CHROOT"
else
  echo "[WARN] StrykerOSS chroot not installed at $STRYKER_CHROOT (no rootfs)."
  echo "       Open the Stryker app once so it downloads/extracts the chroot,"
  echo "       then re-run this script."
fi

# Set up the modprobe config on the host so the driver auto-binds.
MODPROBE_DIR="/system/etc/modprobe.d"
if [ -d "$MODPROBE_DIR" ]; then
  mkdir -p "$MODPROBE_DIR"
  cat > "$MODPROBE_DIR/rtl8xxxu.conf" <<'EOF'
# Auto-load RTL8188FU/RTL8188FTV (USB ID 0bda:f179) adapter.
alias usb:v0BDApF179d*dc*dsc*dp*icFFiscFFipFFin* rtl8xxxu
options rtl8xxxu rtl8xxxu_debug=0
EOF
  echo "[OK] Modprobe config written to $MODPROBE_DIR/rtl8xxxu.conf"
else
  # Try /etc/modprobe.d as fallback.
  mkdir -p /etc/modprobe.d
  cat > /etc/modprobe.d/rtl8xxxu.conf <<'EOF'
alias usb:v0BDApF179d*dc*dsc*dp*icFFiscFFipFFin* rtl8xxxu
EOF
  echo "[OK] Modprobe config written to /etc/modprobe.d/rtl8xxxu.conf"
fi

# Run depmod if available to update module dependencies.
if command -v depmod >/dev/null 2>&1; then
  depmod -a "$KREL" 2>/dev/null || true
  echo "[OK] Ran depmod for $KREL"
fi

# Make the module loadable on boot by adding to /etc/modules-load.d if it exists.
if [ -d /etc/modules-load.d ]; then
  echo "rtl8xxxu" > /etc/modules-load.d/rtl8xxxu.conf
  echo "[OK] Added rtl8xxxu to /etc/modules-load.d/"
fi

echo "StrykerOSS setup done at $STRYKER_DIR (chroot: $STRYKER_CHROOT)"