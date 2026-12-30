#!/usr/bin/env bash
set -euo pipefail
: "${KERNEL_SRC:?}"
: "${WORK_DIR:?}"
: "${CLANG_DIR:?}"

# GPL-2.0 driver source ported for 5.15 by KareemAksh.
# Pin the exact source commit; never consume a moving main branch.
readonly DRIVER_REPO="https://github.com/KareemAksh/android-gki-wifi-injection.git"
readonly DRIVER_COMMIT="e17efc7e23eb89bbf90f1c6b04bcb8512a35d571"
readonly SRC_ROOT="${WORK_DIR}/third_party/android-gki-wifi-injection"
readonly DRIVER_DIR="${SRC_ROOT}/driver"
readonly OUT_DIR="${WORK_DIR}/out/dist"
readonly MODULES_OUT="${WORK_DIR}/out/modules"

export PATH="${CLANG_DIR}/bin:$PATH"
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-nethunter}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github}"

MAKE_FLAGS=(
  -j"$(nproc)"
  O="$OUT_DIR"
  ARCH=arm64
  SUBARCH=arm64
  LLVM=1
  LLVM_IAS=1
  CC=clang
  HOSTCC=clang
  HOSTCXX=clang++
  HOSTLD=ld.lld
  LD=ld.lld
  AR=llvm-ar
  NM=llvm-nm
  OBJCOPY=llvm-objcopy
  OBJDUMP=llvm-objdump
  STRIP=llvm-strip
  CROSS_COMPILE=aarch64-linux-gnu-
  KBUILD_BUILD_USER="$KBUILD_BUILD_USER"
  KBUILD_BUILD_HOST="$KBUILD_BUILD_HOST"
  LOCALVERSION=
)

mkdir -p "$(dirname "$SRC_ROOT")"
if [ ! -d "$SRC_ROOT/.git" ]; then
  git clone --filter=blob:none --no-checkout "$DRIVER_REPO" "$SRC_ROOT"
fi
git -C "$SRC_ROOT" fetch --depth=1 origin "$DRIVER_COMMIT"
git -C "$SRC_ROOT" checkout --detach "$DRIVER_COMMIT"
ACTUAL_COMMIT="$(git -C "$SRC_ROOT" rev-parse HEAD)"
[ "$ACTUAL_COMMIT" = "$DRIVER_COMMIT" ] || {
  echo "[FAIL] rtl8xxxu source pin mismatch: $ACTUAL_COMMIT"; exit 1;
}
[ -s "$DRIVER_DIR/rtl8188fufw_fw.h" ] || {
  echo "[FAIL] RTL8188FU embedded firmware header missing"; exit 1;
}
grep -q 'rtl8188fufw_fw.h' "$DRIVER_DIR/rtl8xxxu_core.c" || {
  echo "[FAIL] RTL8188FU firmware is not embedded in the pinned driver source"; exit 1;
}

PATCH_FILE="$WORK_DIR/patches/rtl8xxxu-power-on-retry.patch"
[ -s "$PATCH_FILE" ] || {
  echo "[FAIL] RTL8188FU power-on retry patch missing"; exit 1;
}
if git -C "$SRC_ROOT" apply --reverse --check "$PATCH_FILE" >/dev/null 2>&1; then
  echo "[INFO] RTL8188FU power-on retry patch already applied"
else
  git -C "$SRC_ROOT" apply "$PATCH_FILE"
  echo "[OK] Applied RTL8188FU power-on retry patch"
fi
grep -q 'RTL8188FU power-on retry' "$DRIVER_DIR/rtl8xxxu_8188f.c" || {
  echo "[FAIL] RTL8188FU power-on retry patch not present"; exit 1;
}

KREL="$(make -s "${MAKE_FLAGS[@]}" kernelrelease)"
echo "[INFO] Building pinned RTL8XXXU/RTL8188FU driver for $KREL"
make "${MAKE_FLAGS[@]}" M="$DRIVER_DIR" modules
make "${MAKE_FLAGS[@]}" M="$DRIVER_DIR" \
  INSTALL_MOD_PATH="$MODULES_OUT" INSTALL_MOD_DIR=extra \
  INSTALL_MOD_STRIP=1 modules_install

MODULE="$MODULES_OUT/lib/modules/$KREL/extra/rtl8xxxu.ko"
[ -s "$MODULE" ] || {
  echo "[FAIL] external rtl8xxxu.ko was not installed"; exit 1;
}
VERMAGIC="$(modinfo -F vermagic "$MODULE")"
case "$VERMAGIC" in
  "$KREL"*) ;;
  *) echo "[FAIL] rtl8xxxu vermagic mismatch: $VERMAGIC (expected $KREL)"; exit 1 ;;
esac
depmod -b "$MODULES_OUT" "$KREL"
echo "[OK] Built and staged rtl8xxxu.ko from $DRIVER_COMMIT"
echo "[INFO] Module is packaged; automatic loading remains disabled. Load manually per WIFI-MONITOR.txt."
