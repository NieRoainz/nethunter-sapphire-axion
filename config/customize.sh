#!/system/bin/sh
# Sourced by the Magisk module installer or the KernelSU Next module installer.
# The OrangeFox recovery path uses AnyKernel3's update-binary and never sources
# this file.

fail() {
  ui_print "! $1"
  abort "! $1"
}

validate_kernel_image() {
  IMG="$1"
  [ -s "$IMG" ] || return 1
  SIZE="$(wc -c < "$IMG" | tr -d ' ')"
  [ "$SIZE" -gt 1048576 ] || return 1
  # ARM64 Linux Image magic "ARMd" at offset 0x38 when od is available.
  if command -v od >/dev/null 2>&1; then
    MAGIC="$(dd if="$IMG" bs=1 skip=56 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n')"
    [ "$MAGIC" = "41524d64" ] || return 1
  fi
  return 0
}

is_block_or_test_file() {
  [ -b "$1" ] && return 0
  [ "${NETHUNTER_TEST_ALLOW_FILE:-0}" = "1" ] && [ -f "$1" ] && return 0
  return 1
}

ui_print "- Nethunter-Roains-Kernel: sapphire"
ui_print "- Preparing active-slot boot installation"

[ "$MODPATH" ] || fail "MODPATH is not set; unsupported installer context"
validate_kernel_image "$MODPATH/Image" || fail "Kernel Image missing or invalid (not an ARM64 Image)"

DEVICE="$(getprop ro.product.device 2>/dev/null)"
PRODUCT="$(getprop ro.build.product 2>/dev/null)"
VDEVICE="$(getprop ro.product.vendor.device 2>/dev/null)"
case " $DEVICE $PRODUCT $VDEVICE " in
  *" sapphire "*) ;;
  *) fail "Unsupported device: $DEVICE / $PRODUCT / $VDEVICE" ;;
esac

SLOT="$(getprop ro.boot.slot_suffix 2>/dev/null)"
if [ -z "$SLOT" ]; then
  SLOT="$(sed -n 's/.*androidboot.slot_suffix=\([^ ]*\).*/\1/p' /proc/cmdline 2>/dev/null | head -n1)"
fi
case "$SLOT" in
  _a|_b) ;;
  *) fail "Cannot safely determine active A/B slot: '$SLOT'" ;;
esac

BOOTDEV=""
for BASE in ${NETHUNTER_BLOCK_DIRS:-/dev/block/bootdevice/by-name /dev/block/by-name}; do
  CANDIDATE="$BASE/boot$SLOT"
  if is_block_or_test_file "$CANDIDATE"; then BOOTDEV="$CANDIDATE"; break; fi
done
if [ -z "$BOOTDEV" ]; then
  for CANDIDATE in /dev/block/platform/*/by-name/boot"$SLOT" /dev/block/platform/*/*/by-name/boot"$SLOT"; do
    if is_block_or_test_file "$CANDIDATE"; then BOOTDEV="$CANDIDATE"; break; fi
  done
fi
[ -n "$BOOTDEV" ] || fail "Active boot partition not found"
ui_print "- Target: $BOOTDEV"

BACKUP_DIR="${NETHUNTER_BACKUP_ROOT:-/data/adb/nethunter-roains-kernel}"
BACKUP="$BACKUP_DIR/boot$SLOT-stock.img"
mkdir -p "$BACKUP_DIR" || fail "Cannot create boot backup directory"
if [ ! -s "$BACKUP" ]; then
  ui_print "- Creating one-time stock boot backup"
  dd if="$BOOTDEV" of="$BACKUP" bs=4M 2>/dev/null || {
    rm -f "$BACKUP"
    fail "Stock boot backup failed; refusing to flash"
  }
  sync
fi
[ -s "$BACKUP" ] || fail "Stock boot backup is missing; refusing to flash"

# KernelSU Next / SukiSU manager path: ksud parses and repacks the existing
# boot image. --no-install keeps the existing LKM marker and preserves root.
KSUD=""
if [ -n "${NETHUNTER_KSUD:-}" ] && [ -x "${NETHUNTER_KSUD}" ]; then
  KSUD="$NETHUNTER_KSUD"
else
  for CANDIDATE in /data/adb/ksud /data/adb/ksu/bin/ksud /data/adb/sukisu/bin/ksud; do
    if [ -x "$CANDIDATE" ]; then KSUD="$CANDIDATE"; break; fi
  done
fi
if [ "${KSU:-}" = true ] || [ -n "$KSUD" ]; then
  [ -n "$KSUD" ] || KSUD="$(command -v ksud 2>/dev/null)"
  [ -x "$KSUD" ] || fail "KernelSU environment detected but ksud is unavailable"
  ui_print "- Using ksud boot-patch; replacing kernel and preserving the existing ramdisk/root"
  "$KSUD" boot-patch --boot "$BOOTDEV" --kernel "$MODPATH/Image" --flash --kmi android13-5.15 --no-install || {
    fail "ksud boot-patch failed; stock backup retained at $BACKUP"
  }
else
  # Magisk app path. Magisk ships an arm64-compatible magiskboot here.
  MAGISKBOOT="${NETHUNTER_MAGISKBOOT:-/data/adb/magisk/magiskboot}"
  [ -x "$MAGISKBOOT" ] || fail "Magisk magiskboot not found; refusing unsafe raw kernel write"
  WORK="$MODPATH/.boot-work"
  rm -rf "$WORK"
  mkdir -p "$WORK" || fail "Cannot create boot work directory"
  dd if="$BOOTDEV" of="$WORK/boot.img" bs=4M 2>/dev/null || fail "Cannot read active boot image"
  (
    cd "$WORK" || exit 1
    "$MAGISKBOOT" unpack -h boot.img >/dev/null 2>&1 || exit 1
    [ -s kernel ] || exit 1
    cp "$MODPATH/Image" kernel || exit 1
    "$MAGISKBOOT" repack boot.img new-boot.img >/dev/null 2>&1 || exit 1
    [ -s new-boot.img ] || exit 1
  ) || fail "Magisk boot image repack failed; stock backup retained at $BACKUP"

  NEW_SIZE="$(wc -c < "$WORK/new-boot.img" | tr -d ' ')"
  PART_SIZE="$(blockdev --getsize64 "$BOOTDEV" 2>/dev/null)"
  if [ "${NETHUNTER_TEST_ALLOW_FILE:-0}" = "1" ] && [ -f "$BOOTDEV" ]; then
    PART_SIZE="$(wc -c < "$BOOTDEV" | tr -d ' ')"
  fi
  case "$NEW_SIZE:$PART_SIZE" in
    *[!0-9:]*|:*) fail "Cannot validate repacked boot image size" ;;
  esac
  [ "$NEW_SIZE" -gt 0 ] && [ "$NEW_SIZE" -le "$PART_SIZE" ] || fail "Repacked boot image does not fit target partition"
  dd if="$WORK/new-boot.img" of="$BOOTDEV" bs=4M conv=fsync 2>/dev/null || {
    fail "Boot write failed; stock backup retained at $BACKUP"
  }
  sync
  rm -rf "$WORK"
fi

ui_print "- Kernel image installed to $BOOTDEV"
# Copy RTL8188FTV module to /sdcard for manual loading
RTL_MODULE="$(find "$MODPATH" -name 'rtl8xxxu.ko' 2>/dev/null | head -n1)"
if [ -n "$RTL_MODULE" ]; then
  mkdir -p /sdcard 2>/dev/null
  cp "$RTL_MODULE" /sdcard/rtl8188fu.ko 2>/dev/null && ui_print "- RTL8188FTV module copied to /sdcard/rtl8188fu.ko" || ui_print "- RTL8188FTV module copy to /sdcard failed"
fi
ui_print "- Stock boot backup: $BACKUP"
ui_print "- Rollback: dd if=$BACKUP of=$BOOTDEV (root shell or recovery)"
ui_print "- Do not wipe the boot backup until the device boots and works."
