#!/usr/bin/env bash
# Load the external RTL8188FU / RTL8188FTV (USB ID 0bda:f179) adapter on
# Kali NetHunter or Stryker OSS. Run as root on the device or in the chroot.

set -u

if [ "$(id -u 2>/dev/null || echo 1)" -ne 0 ]; then
  echo "[ERROR] This script must run as root." >&2
  exit 1
fi

target_vid="0bda"
target_pid="f179"
target_id="${target_vid}:${target_pid}"

find_usb_device() {
  for dev in /sys/bus/usb/devices/*; do
    [ -r "$dev/idVendor" ] && [ -r "$dev/idProduct" ] || continue
    vid="$(cat "$dev/idVendor" 2>/dev/null | tr 'A-F' 'a-f')"
    pid="$(cat "$dev/idProduct" 2>/dev/null | tr 'A-F' 'a-f')"
    if [ "$vid" = "$target_vid" ] && [ "$pid" = "$target_pid" ]; then
      basename "$dev"
      return 0
    fi
  done
  return 1
}

usb_sysfs_path() {
  for dev in /sys/bus/usb/devices/*; do
    [ -r "$dev/idVendor" ] && [ -r "$dev/idProduct" ] || continue
    vid="$(cat "$dev/idVendor" 2>/dev/null | tr 'A-F' 'a-f')"
    pid="$(cat "$dev/idProduct" 2>/dev/null | tr 'A-F' 'a-f')"
    if [ "$vid" = "$target_vid" ] && [ "$pid" = "$target_pid" ]; then
      printf '%s\n' "$dev"
      return 0
    fi
  done
  return 1
}

module_loaded() {
  grep -q "^$1 " /proc/modules 2>/dev/null
}

find_module() {
  name="$1"
  krel="$(uname -r)"
  for dir in \
    "/system/lib/modules/$krel/extra" \
    "/lib/modules/$krel/extra" \
    "/data/local/stryker/release/lib/modules/$krel/extra" \
    "/sdcard/Stryker/drivers" \
    "/sdcard" \
    "."; do
    if [ -s "$dir/$name" ]; then
      printf '%s\n' "$dir/$name"
      return 0
    fi
  done
  return 1
}

find_firmware() {
  for path in \
    /lib/firmware/rtlwifi/rtl8188fufw.bin \
    /system/etc/firmware/rtlwifi/rtl8188fufw.bin \
    /system/lib/firmware/rtlwifi/rtl8188fufw.bin \
    /vendor/firmware/rtlwifi/rtl8188fufw.bin \
    /data/local/stryker/release/lib/firmware/rtlwifi/rtl8188fufw.bin \
    /sdcard/Stryker/firmware/rtlwifi/rtl8188fufw.bin \
    /sdcard/Stryker/firmware/rtl8188fufw.bin ; do
    if [ -s "$path" ]; then
      printf '%s\n' "$path"
      return 0
    fi
  done
  return 1
}

echo "[INFO] Looking for USB adapter ${target_id}..."
usb_dev="$(find_usb_device || true)"
if [ -z "$usb_dev" ]; then
  echo "[ERROR] USB adapter ${target_id} is not connected." >&2
  exit 1
fi
echo "[OK] USB adapter found: ${usb_dev}"

usb_path="$(usb_sysfs_path || true)"
if [ -n "$usb_path" ] && [ -e "$usb_path/driver" ]; then
  drv="$(basename "$(readlink -f "$usb_path/driver" 2>/dev/null)" 2>/dev/null || true)"
  if [ "$drv" = "rtl8xxxu" ]; then
    echo "[OK] rtl8xxxu is already bound to ${usb_dev}."
  else
    echo "[INFO] USB device is currently bound to: ${drv:-none}"
  fi
fi

# Firmware is embedded in rtl8xxxu.ko, but keep a separate file discoverable
# when one is available.
fw_path="$(find_firmware || true)"
if [ -n "$fw_path" ]; then
  echo "[OK] Firmware found: $fw_path"
  if [ ! -s /lib/firmware/rtlwifi/rtl8188fufw.bin ]; then
    # /lib may be read-only on Android; ignore failures since the firmware is
    # embedded in rtl8xxxu.ko.
    mkdir -p /lib/firmware/rtlwifi 2>/dev/null || true
    cp -f "$fw_path" /lib/firmware/rtlwifi/rtl8188fufw.bin 2>/dev/null || true
  fi
else
  echo "[INFO] No separate firmware file found; using firmware embedded in rtl8xxxu.ko."
fi

# Load mac80211 only when it is not already present. The device's existing
# cfg80211 must remain in place.
if ! module_loaded mac80211; then
  mac_module="$(find_module mac80211.ko || true)"
  if [ -z "$mac_module" ]; then
    echo "[ERROR] mac80211.ko was not found." >&2
    exit 1
  fi
  echo "[INFO] Loading mac80211 from $mac_module"
  if ! insmod "$mac_module"; then
    echo "[ERROR] Failed to load mac80211.ko. Check dmesg for details." >&2
    exit 1
  fi
else
  echo "[OK] mac80211 is already loaded."
fi

if ! module_loaded rtl8xxxu; then
  rtl_module="$(find_module rtl8xxxu.ko || true)"
  if [ -z "$rtl_module" ]; then
    echo "[ERROR] rtl8xxxu.ko was not found." >&2
    exit 1
  fi
  echo "[INFO] Loading rtl8xxxu from $rtl_module"
  if ! insmod "$rtl_module"; then
    echo "[ERROR] Failed to load rtl8xxxu.ko. Check dmesg for details." >&2
    exit 1
  fi
else
  echo "[OK] rtl8xxxu is already loaded."
fi

# Give USB binding and netdev registration time to complete.
sleep 2

# If the adapter is present but no interface was created, retry once. This
# handles a module that loaded before the USB device was ready.
external_iface=""
for iface in /sys/class/net/*; do
  [ -e "$iface" ] || continue
  name="$(basename "$iface")"
  if [ -L "$iface/device/driver" ]; then
    drv="$(basename "$(readlink -f "$iface/device/driver" 2>/dev/null)" 2>/dev/null || true)"
    if [ "$drv" = "rtl8xxxu" ]; then
      external_iface="$name"
      break
    fi
  fi
done

if [ -z "$external_iface" ] && module_loaded rtl8xxxu; then
  echo "[INFO] No rtl8xxxu interface found yet; reloading the driver once."
  rmmod rtl8xxxu 2>/dev/null || true
  sleep 1
  rtl_module="$(find_module rtl8xxxu.ko || true)"
  if [ -n "$rtl_module" ]; then
    insmod "$rtl_module" || true
  fi
  sleep 2
  for iface in /sys/class/net/*; do
    [ -e "$iface" ] || continue
    name="$(basename "$iface")"
    if [ -L "$iface/device/driver" ]; then
      drv="$(basename "$(readlink -f "$iface/device/driver" 2>/dev/null)" 2>/dev/null || true)"
      if [ "$drv" = "rtl8xxxu" ]; then
        external_iface="$name"
        break
      fi
    fi
  done
fi

if [ -n "$external_iface" ]; then
  echo "[PASS] External wireless interface detected: $external_iface"
  echo "[INFO] Use this interface name dynamically; do not assume wlan1."
  if command -v iw >/dev/null 2>&1; then
    iw dev "$external_iface" info 2>/dev/null || true
  fi
else
  echo "[WARN] rtl8xxxu loaded, but no wireless interface is registered yet."
  echo "[WARN] Check dmesg, firmware availability, and USB power."
  echo "[INFO] Adapter: ${target_id}; USB device: ${usb_dev}"
fi

echo "[INFO] Current wireless interfaces:"
if command -v iw >/dev/null 2>&1; then
  iw dev 2>/dev/null || true
else
  ls /sys/class/net 2>/dev/null || true
fi

echo "[INFO] Loaded modules:"
lsmod 2>/dev/null | grep -E '^(mac80211|rtl8xxxu|cfg80211) ' || true