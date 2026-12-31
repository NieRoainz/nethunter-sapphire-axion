#!/usr/bin/env bash
set -euo pipefail

: "${WORK_DIR:=$GITHUB_WORKSPACE}"
: "${KERNEL_SRC:?KERNEL_SRC is required}"
: "${DRIVER_REPO:?DRIVER_REPO is required}"
: "${DRIVER_COMMIT:?DRIVER_COMMIT is required}"

WORK_DIR="${WORK_DIR}"
DRIVER_REPO="${DRIVER_REPO}"
DRIVER_COMMIT="${DRIVER_COMMIT}"

echo "[INFO] Starting RTL8188FTV/RTL8188FU driver build"

# Clone driver source
SRC_ROOT="${WORK_DIR}/driver_src"
mkdir -p "$(dirname "$SRC_ROOT")"
if [ ! -d "$SRC_ROOT/.git" ]; then
  git clone --filter=blob:none --no-checkout "$DRIVER_REPO" "$SRC_ROOT"
fi
git -C "$SRC_ROOT" fetch --depth=1 origin "$DRIVER_COMMIT"
git -C "$SRC_ROOT" checkout --detach "$DRIVER_COMMIT"
ACTUAL_COMMIT="$(git -C "$SRC_ROOT" rev-parse HEAD)"
if [ "$ACTUAL_COMMIT" != "$DRIVER_COMMIT" ]; then
  echo "[FAIL] Driver commit mismatch: $ACTUAL_COMMIT vs $DRIVER_COMMIT"; exit 1
fi
echo "[OK] Driver source at $ACTUAL_COMMIT"

# Verify driver source has firmware
SRC_ROOT="${WORK_DIR}/driver_src"
DRIVER_DIR="$SRC_ROOT/driver"
[ -s "$DRIVER_DIR/rtl8188fufw_fw.h" ] || { echo "[FAIL] RTL8188FU firmware header missing"; exit 1; }
grep -q 'rtl8188fufw_fw.h' "$DRIVER_DIR/rtl8xxxu_core.c" || { echo "[FAIL] Firmware not embedded"; exit 1; }
echo "[OK] Driver source verified with firmware"

# Apply power-on retry patch
PATCH_FILE="${WORK_DIR}/patches/rtl8xxxu-power-on-retry.patch"
[ -s "$PATCH_FILE" ] || { echo "[FAIL] Power-on retry patch missing"; exit 1; }
if git -C "$SRC_ROOT" apply --reverse --check "$PATCH_FILE" >/dev/null 2>&1; then
  echo "[INFO] Power-on retry patch already applied"
else
  git -C "$SRC_ROOT" apply "$PATCH_FILE"
  echo "[OK] Applied power-on retry patch"
fi
grep -q 'RTL8188FU power-on retry' "$SRC_ROOT/driver/rtl8xxxu_8188f.c" || { echo "[FAIL] Patch not applied"; exit 1; }
echo "[OK] Patch verification passed"

echo "[INFO] RTL8188FTV driver source prepared successfully"