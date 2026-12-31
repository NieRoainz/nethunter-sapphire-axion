#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CASE_TD=""

echo "[TEST] Static installer script checks"
sh -n "$ROOT/config/customize.sh"
sh -n "$ROOT/config/anykernel.sh"
sh -n "$ROOT/config/service.sh"
grep -q '^split_boot;' "$ROOT/config/anykernel.sh"
grep -q '^flash_boot;' "$ROOT/config/anykernel.sh"
if grep -q '^dump_boot;\|^write_boot;' "$ROOT/config/anykernel.sh"; then
  echo "[FAIL] split-boot config calls dump_boot/write_boot"; exit 1
fi
grep -q '^BLOCK=boot;' "$ROOT/config/anykernel.sh"
grep -q '^IS_SLOT_DEVICE=1;' "$ROOT/config/anykernel.sh"
grep -q '^do.devicecheck=1' "$ROOT/config/anykernel.sh"
grep -q '^do.modules=1' "$ROOT/config/anykernel.sh"
grep -Fxq 'id=nethunter_roains_kernel' "$ROOT/config/module.prop"
grep -q '^name=Nethunter-Roains-Kernel$' "$ROOT/config/module.prop"
grep -q '^version=5.15.223-g9860b31beb0b$' "$ROOT/config/module.prop"
grep -q '^monitor_mode_concurrency=1$' "$ROOT/config/WCNSS_qcom_cfg.ini"
[ -s "$ROOT/config/WIFI-MONITOR.txt" ]
[ -s "$ROOT/patches/rtl8xxxu-power-on-retry.patch" ]
grep -q 'RTL8188FU power-on retry' "$ROOT/patches/rtl8xxxu-power-on-retry.patch"
grep -q 'rtl8xxxu-power-on-retry.patch' "$ROOT/scripts/build-rtl8xxxu.sh"
echo "[PASS] Installer script static checks"

make_modpath() {
  local mod="$1"
  rm -rf "$mod"
  mkdir -p "$mod"
  head -c 2097152 /dev/zero > "$mod/Image"
  printf 'ARMd' | dd of="$mod/Image" bs=1 seek=56 conv=notrunc 2>/dev/null
}

run_customize() {
  # $1 = mode (magisk|ksu), $2 = device name, $3 = image type (ok|bad), $4 = slot
  local mode="$1" device="$2" imtype="$3" slot="$4"
  local td="$TMP/case-$mode-$device-$imtype"
  rm -rf "$td"; mkdir -p "$td/dev" "$td/data"
  local mod="$td/mod"
  make_modpath "$mod"
  if [ "$imtype" = "bad" ]; then printf 'not-a-kernel' > "$mod/Image"; fi
  head -c 4194304 /dev/zero > "$td/dev/boot$slot"
  printf 'ORIGINAL-BOOT' >> "$td/dev/boot$slot"
  cp "$td/dev/boot$slot" "$td/original.img"
  cat > "$td/magiskboot" <<'EOF'
#!/bin/sh
case "$1" in
  unpack) [ -f boot.img ] || exit 1; printf 'OLD-KERNEL' > kernel; printf 'RAMDISK' > ramdisk.cpio ;;
  repack) [ -s kernel ] || exit 1; cat kernel > new-boot.img; printf 'RAMDISK' >> new-boot.img ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$td/magiskboot"
  cat > "$td/ksud" <<EOF
#!/bin/sh
echo "\$@" > "$td/ksud.args"
exit 0
EOF
  chmod +x "$td/ksud"
  (
    export MODPATH="$mod"
    export NETHUNTER_BLOCK_DIRS="$td/dev"
    export NETHUNTER_TEST_ALLOW_FILE=1
    export NETHUNTER_BACKUP_ROOT="$td/data"
    export NETHUNTER_MAGISKBOOT="$td/magiskboot"
    export NETHUNTER_KSUD=""
    export KSU=""
    ui_print() { echo "$*"; }
    abort() { echo "ABORT: $*" >&2; exit 1; }
    getprop() {
      case "$1" in
        ro.product.device) echo "$device" ;;
        ro.boot.slot_suffix) echo "$slot" ;;
        *) echo "" ;;
      esac
    }
    if [ "$mode" = "ksu" ]; then
      export NETHUNTER_KSUD="$td/ksud"
    fi
    # shellcheck disable=SC1091
    . "$ROOT/config/customize.sh"
  ) > "$td/out.log" 2>&1
  local rc=$?
  CASE_TD="$td"
  return $rc
}

echo "[TEST] Magisk manager path simulation (happy path)"
set +e; run_customize magisk sapphire ok _a; rc=$?; set -e
td="$CASE_TD"
if [ "$rc" != 0 ]; then echo "[FAIL] Magisk simulation failed"; cat "$td/out.log"; exit 1; fi
cmp -s "$td/original.img" "$td/data/boot_a-stock.img" || { echo "[FAIL] Magisk backup differs from original"; exit 1; }
if cmp -s "$td/original.img" "$td/dev/boot_a"; then echo "[FAIL] Magisk did not write boot image"; exit 1; fi
grep -q 'Rollback:' "$td/out.log"
echo "[PASS] Magisk simulation: backup + repack + write"

echo "[TEST] KernelSU Next manager path simulation (happy path)"
set +e; run_customize ksu sapphire ok _b; rc=$?; set -e
td="$CASE_TD"
if [ "$rc" != 0 ]; then echo "[FAIL] KSU simulation failed"; cat "$td/out.log"; exit 1; fi
grep -Fxq "boot-patch --boot $td/dev/boot_b --kernel $td/mod/Image --flash --kmi android13-5.15 --no-install" "$td/ksud.args" || {
  echo "[FAIL] Unexpected ksud arguments: $(cat "$td/ksud.args")"; exit 1; }
cmp -s "$td/original.img" "$td/data/boot_b-stock.img" || { echo "[FAIL] KSU backup differs from original"; exit 1; }
echo "[PASS] KernelSU Next simulation: backup + verified ksud boot-patch flags"

echo "[TEST] Failure paths fail closed"
set +e; run_customize magisk wrongdev ok _a; rc=$?; set -e
td="$CASE_TD"
if [ "$rc" = 0 ]; then echo "[FAIL] wrong device accepted"; exit 1; fi
cmp -s "$td/original.img" "$td/dev/boot_a" || { echo "[FAIL] boot changed on wrong device"; exit 1; }
set +e; run_customize magisk sapphire bad _a; rc=$?; set -e
td="$CASE_TD"
if [ "$rc" = 0 ]; then echo "[FAIL] invalid kernel image accepted"; exit 1; fi
cmp -s "$td/original.img" "$td/dev/boot_a" || { echo "[FAIL] boot changed on invalid image"; exit 1; }
echo "[PASS] Failure paths abort without writing boot"

echo "[PASS] All script-level installer checks passed (device/recovery tests still required)"
