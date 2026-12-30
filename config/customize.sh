#!/system/bin/sh
# Sourced by Magisk module_installer.sh or KernelSU's module installer.
# Recovery uses AnyKernel3's update-binary and does not source this file.

fail() {
  ui_print "! $1"
  abort "! $1"
}

ui_print "- Nethunter-Roains-Kernel: sapphire"
ui_print "- Preparing active-slot boot installation"

[ "$MODPATH" ] || fail "MODPATH is not set; unsupported installer context"
[ -s "$MODPATH/Image" ] || fail "Kernel Image missing from module ZIP"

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
for BASE in /dev/block/bootdevice/by-name /dev/block/by-name; do
  CANDIDATE="$BASE/boot$SLOT"
  if [ -b "$CANDIDATE" ]; then BOOTDEV="$CANDIDATE"; break; fi
done
if [ -z "$BOOTDEV" ]; then
  for CANDIDATE in /dev/block/platform/*/by-name/boot"$SLOT" /dev/block/platform/*/*/by-name/boot"$SLOT"; do
    if [ -b "$CANDIDATE" ]; then BOOTDEV="$CANDIDATE"; break; fi
  done
fi
[ -b "$BOOTDEV" ] || fail "Active boot partition not found"
ui_print "- Target: $BOOTDEV"

BACKUP_DIR=/data/adb/nethunter-roains-kernel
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

# KernelSU / SukiSU manager path: ksud parses and repacks the existing boot image.
KSUD=""
for CANDIDATE in /data/adb/ksud /data/adb/ksu/bin/ksud /data/adb/sukisu/bin/ksud; do
  if [ -x "$CANDIDATE" ]; then KSUD="$CANDIDATE"; break; fi
done
if [ "$KSU" = true ] || [ -n "$KSUD" ]; then
  [ -n "$KSUD" ] || KSUD="$(command -v ksud 2>/dev/null)"
  [ -x "$KSUD" ] || fail "KernelSU environment detected but ksud is unavailable"
  ui_print "- Using ksud boot-patch; replacing kernel and preserving the existing ramdisk/root"
  "$KSUD" boot-patch --boot "$BOOTDEV" --kernel "$MODPATH/Image" --flash --kmi android13-5.15 --no-install || {
    fail "ksud boot-patch failed; stock backup retained at $BACKUP"
  }
else
  # Magisk app path. Magisk ships an arm64-compatible magiskboot here.
  MAGISKBOOT=/data/adb/magisk/magiskboot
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
ui_print "- Stock boot backup: $BACKUP"
