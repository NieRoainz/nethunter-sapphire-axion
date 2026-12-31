#!/system/bin/sh
# Magisk module service script: auto-load RTL8188FU (0bda:f179) driver on boot.
# Runs as root after boot is complete.

MODDIR="${MODDIR:-/data/adb/modules/nethunter_roains_kernel}"
SHELL_LOG="/data/adb/nethunter-roains-kernel/service.log"

mkdir -p /data/adb/nethunter-roains-kernel 2>/dev/null

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$SHELL_LOG"
}

# Wait for boot to complete.
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
  sleep 2
done

log "Boot completed; attempting RTL8188FU auto-load."

# Check if the USB adapter is present.
target_vid="0bda"
target_pid="f179"
usb_found=0
for dev in /sys/bus/usb/devices/*; do
  [ -r "$dev/idVendor" ] && [ -r "$dev/idProduct" ] || continue
  vid="$(cat "$dev/idVendor" 2>/dev/null | tr 'A-F' 'a-f')"
  pid="$(cat "$dev/idProduct" 2>/dev/null | tr 'A-F' 'a-f')"
  if [ "$vid" = "$target_vid" ] && [ "$pid" = "$target_pid" ]; then
    usb_found=1
    break
  fi
done

if [ "$usb_found" = "0" ]; then
  log "USB adapter 0bda:f179 not connected; skipping auto-load."
  exit 0
fi

# Find the module.
krel="$(uname -r)"
rtl_module=""
for dir in /system/lib/modules/$krel/extra /lib/modules/$krel/extra /data/local/stryker/release/lib/modules/$krel/extra; do
  if [ -s "$dir/rtl8xxxu.ko" ]; then
    rtl_module="$dir/rtl8xxxu.ko"
    break
  fi
done

if [ -z "$rtl_module" ]; then
  log "rtl8xxxu.ko not found; cannot auto-load."
  exit 1
fi

# Load mac80211 if not already present.
if ! grep -q '^mac80211 ' /proc/modules 2>/dev/null; then
  mac_module=""
  for dir in /system/lib/modules/$krel/extra /lib/modules/$krel/extra /data/local/stryker/release/lib/modules/$krel/extra; do
    if [ -s "$dir/mac80211.ko" ]; then
      mac_module="$dir/mac80211.ko"
      break
    fi
  done
  if [ -n "$mac_module" ]; then
    insmod "$mac_module" 2>/dev/null
    log "Loaded mac80211 from $mac_module"
  fi
fi

# Load rtl8xxxu if not already present.
if ! grep -q '^rtl8xxxu ' /proc/modules 2>/dev/null; then
  insmod "$rtl_module" 2>/dev/null
  log "Loaded rtl8xxxu from $rtl_module"
fi

# Wait for interface registration.
sleep 3

# Detect the interface.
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

if [ -n "$external_iface" ]; then
  log "External wireless interface auto-created: $external_iface"
else
  log "Warning: rtl8xxxu loaded but no wireless interface registered."
fi
