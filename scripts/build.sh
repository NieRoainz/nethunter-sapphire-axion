#!/usr/bin/env bash
set -euo pipefail
: "${KERNEL_SRC:?}"
: "${WORK_DIR:?}"
: "${CLANG_DIR:?}"
OUT_DIR="${WORK_DIR}/out/dist"
START=$(date +%s)
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-nethunter}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github}"
export PATH="${CLANG_DIR}/bin:$PATH"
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
mkdir -p "$OUT_DIR"
cd "$KERNEL_SRC"
# Show the project name in the kernel version string (uname -v / About device).
# Only UTS_VERSION changes; UTS_RELEASE stays unchanged so vendor module
# vermagic remains compatible with the device's prebuilt modules.
if [ -f "$KERNEL_SRC/scripts/mkcompile_h" ]; then
  sed -i -e 's/^UTS_VERSION=.*/UTS_VERSION="Nethunter-Roains-Kernel"/' \
         -e 's|^UTS_VERSION="\$(echo \$UTS_VERSION.*|UTS_VERSION="Nethunter-Roains-Kernel"|' \
    "$KERNEL_SRC/scripts/mkcompile_h"
  grep -q '^UTS_VERSION="Nethunter-Roains-Kernel"$' "$KERNEL_SRC/scripts/mkcompile_h" || {
    echo "[FAIL] Could not set UTS_VERSION in scripts/mkcompile_h"; exit 1; }
  grep -q 'UTS_VERSION="\$(echo' "$KERNEL_SRC/scripts/mkcompile_h" && {
    echo "[FAIL] mkcompile_h still overwrites UTS_VERSION"; exit 1; }
fi
LOG="${WORK_DIR}/out/build.log"
if [ -s "${WORK_DIR}/device/config.gz" ]; then
  zcat "${WORK_DIR}/device/config.gz" > "$OUT_DIR/.config"
  echo "[INFO] Seeded config from captured target-device /proc/config.gz"
else
  echo "[INFO] Building vendor/sapphire_defconfig"
  make "${MAKE_FLAGS[@]}" vendor/sapphire_defconfig
fi
CFG_FILE="${WORK_DIR}/config/nethunter.config"
if [ -f "$CFG_FILE" ]; then
  echo "[INFO] Applying NetHunter options"
  while IFS= read -r line; do
    line="${line%%#*}"
    case "$line" in
      CONFIG_*=y) ./scripts/config --file "$OUT_DIR/.config" --enable "${line%=*}" ;;
      CONFIG_*=m) ./scripts/config --file "$OUT_DIR/.config" --module "${line%=*}" ;;
      CONFIG_*=n) ./scripts/config --file "$OUT_DIR/.config" --disable "${line%=*}" ;;
      CONFIG_*=*)
        key="${line%%=*}"; value="${line#*=}"
        if [[ "$value" =~ ^[0-9]+$ ]]; then
          ./scripts/config --file "$OUT_DIR/.config" --set-val "$key" "$value"
        else
          ./scripts/config --file "$OUT_DIR/.config" --set-str "$key" "$value"
        fi
        ;;
    esac
  done < "$CFG_FILE"
fi
make "${MAKE_FLAGS[@]}" olddefconfig

# Vendor-module ABI invariants. These options change exported type layouts
# (struct module / struct sk_buff / struct net_device / struct net) and must
# stay identical to the captured target-device config.
for required in CONFIG_MODULES CONFIG_MODVERSIONS CONFIG_DEBUG_INFO_BTF CONFIG_DEBUG_INFO_BTF_MODULES; do
  grep -q "^$required=y$" "$OUT_DIR/.config" || {
    echo "[FAIL] $required must remain enabled for vendor-module ABI compatibility"; exit 1; }
done
for forbidden in CONFIG_MAC80211_MESH CONFIG_CFG80211_WEXT CONFIG_NF_TABLES CONFIG_DEVTMPFS \
  CONFIG_USER_NS CONFIG_PID_NS CONFIG_IPC_NS CONFIG_CHECKPOINT_RESTORE CONFIG_SQUASHFS; do
  grep -q "^$forbidden=y$" "$OUT_DIR/.config" && {
    echo "[FAIL] $forbidden changes exported type layout and breaks vendor module CRCs"; exit 1; }
done

# Fail visibly if the pinned 5.15 source does not provide a requested CAN/SDR
# driver; olddefconfig otherwise silently drops unknown or dependency-blocked options.
for required in \
  CONFIG_CAN CONFIG_CAN_RAW CONFIG_CAN_BCM CONFIG_CAN_DEV CONFIG_CAN_VCAN \
  CONFIG_CAN_GS_USB CONFIG_CAN_SLCAN CONFIG_CAN_KVASER_USB CONFIG_CAN_PEAK_USB CONFIG_CAN_UCAN \
  CONFIG_MEDIA_SUPPORT CONFIG_MEDIA_USB_SUPPORT CONFIG_MEDIA_SDR_SUPPORT CONFIG_MEDIA_DIGITAL_TV_SUPPORT \
  CONFIG_I2C CONFIG_I2C_MUX CONFIG_SPI CONFIG_VIDEO_DEV CONFIG_VIDEO_V4L2 \
  CONFIG_DVB_CORE CONFIG_DVB_USB_V2 CONFIG_DVB_RTL2832 \
  CONFIG_DVB_USB_RTL28XXU CONFIG_DVB_RTL2832_SDR CONFIG_USB_HACKRF \
  CONFIG_USB_AIRSPY CONFIG_USB_MSI2500 CONFIG_CFG80211 CONFIG_MAC80211; do
  grep -Eq "^$required=(y|m)$" "$OUT_DIR/.config" || {
    echo "[FAIL] Requested CAN/SDR/wireless option $required is unavailable or its dependencies are unmet"
    exit 1
  }
done

# Ensure rtl8xxxu (RTL8188FU) is available as a module; olddefconfig may drop it.
if ! grep -qE "^CONFIG_RTL8XXXU=(y|m)$" "$OUT_DIR/.config"; then
  echo "[WARN] CONFIG_RTL8XXXU not set after olddefconfig; re-enabling as module."
  ./scripts/config --file "$OUT_DIR/.config" --module CONFIG_RTL8XXXU || true
fi
echo "[INFO] Building Image and in-tree modules..."
if ! make "${MAKE_FLAGS[@]}" Image modules 2>&1 | tee "$LOG"; then
  echo "[FAIL] build failed"; tail -120 "$LOG"; exit 1
fi
IMAGE_SRC="$OUT_DIR/arch/arm64/boot/Image"
[ -s "$IMAGE_SRC" ] || { echo "[FAIL] Image not produced"; exit 1; }
grep -q 'Nethunter-Roains-Kernel' "$OUT_DIR/include/generated/compile.h" || {
  echo "[FAIL] kernel version display string was not applied"; exit 1; }
cp "$IMAGE_SRC" "$OUT_DIR/Image"
[ -s "$OUT_DIR/Module.symvers" ] || {
  echo "[FAIL] Module.symvers missing; cannot validate MODVERSIONS"; exit 1;
}
MODULES_OUT="${WORK_DIR}/out/modules"
rm -rf "$MODULES_OUT"
mkdir -p "$MODULES_OUT"
make "${MAKE_FLAGS[@]}" INSTALL_MOD_PATH="$MODULES_OUT" INSTALL_MOD_STRIP=1 modules_install
# The final external RTL8188FU module is the patched pinned build. Remove the
# unpatched in-tree rtl8xxxu.ko so it cannot duplicate or shadow that module.
find "$MODULES_OUT/lib/modules" -type f -name 'rtl8xxxu.ko' -delete
KREL="$(make -s "${MAKE_FLAGS[@]}" kernelrelease)"
[ -d "$MODULES_OUT/lib/modules/$KREL" ] || {
  echo "[FAIL] modules_install did not create lib/modules/$KREL"; exit 1;
}
echo "[INFO] Building pinned external RTL8188FU/rtl8xxxu driver..."
bash "$WORK_DIR/scripts/build-rtl8xxxu.sh"
echo "KERNEL_RELEASE=$KREL" >> "${GITHUB_ENV:-/dev/null}"
DURATION=$(( $(date +%s) - START ))
echo "[OK] Kernel and modules built in $((DURATION/60))m $((DURATION%60))s"
