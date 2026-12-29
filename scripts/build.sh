#!/usr/bin/env bash
set -e
: "${KERNEL_SRC:?}"
: "${WORK_DIR:?}"
: "${CLANG_DIR:?}"
OUT_DIR="${WORK_DIR}/out"
START=$(date +%s)
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-nethunter}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github}"
export PATH="${CLANG_DIR}/bin:$PATH"
_CC="clang"
MAKE_FLAGS=(
  -j$(nproc)
  O="${OUT_DIR}/dist"
  ARCH=arm64
  SUBARCH=arm64
  LLVM=1
  LLVM_IAS=1
  CC="$_CC"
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
)
MAKE_FLAGS+=(LOCALVERSION="")
mkdir -p "${OUT_DIR}/dist"
cd "$KERNEL_SRC"
LOG="/tmp/build_sapphire.log"
# Use the running device kernel config so vermagic and symbol CRCs match.
# (Pulled from the device: /proc/config.gz -> device/config.gz)
if [ -f "${WORK_DIR}/device/config.gz" ]; then
  zcat "${WORK_DIR}/device/config.gz" > "${OUT_DIR}/dist/.config"
  echo "[INFO] Seeded .config from device/config.gz"
else
  echo "[INFO] Building defconfig: vendor/sapphire_defconfig"
  make "${MAKE_FLAGS[@]}" vendor/sapphire_defconfig
fi
# Enable important NetHunter options from config/nethunter.config
CFG_FILE="${WORK_DIR}/config/nethunter.config"
if [ -f "$CFG_FILE" ]; then
  echo "[INFO] Applying NetHunter config from $CFG_FILE"
  while IFS= read -r line; do
    line="${line%%#*}"
    case "$line" in
      CONFIG_*=y) ./scripts/config --file "${OUT_DIR}/dist/.config" --enable "${line%=*}" ;;
      CONFIG_*=m) ./scripts/config --file "${OUT_DIR}/dist/.config" --module "${line%=*}" ;;
      CONFIG_*=n) ./scripts/config --file "${OUT_DIR}/dist/.config" --disable "${line%=*}" ;;
      CONFIG_*=*)
        _val="${line#*=}"
        if [[ "$_val" =~ ^[0-9]+$ ]]; then
          ./scripts/config --file "${OUT_DIR}/dist/.config" --set-val "${line%%=*}" "$_val"
        else
          ./scripts/config --file "${OUT_DIR}/dist/.config" --set-str "${line%%=*}" "$_val"
        fi
        ;;
    esac
  done < "$CFG_FILE"
fi
make "${MAKE_FLAGS[@]}" olddefconfig
echo "[INFO] Building Image + modules..."
if ! make "${MAKE_FLAGS[@]}" Image modules 2>&1 | tee "$LOG"; then
  echo "[FAIL] build failed:"; tail -100 "$LOG"; exit 1
fi
if [ -f "${OUT_DIR}/dist/arch/arm64/boot/Image" ]; then
  cp "${OUT_DIR}/dist/arch/arm64/boot/Image" "${OUT_DIR}/dist/Image"
  echo "[OK] Image built"
else
  echo "[FAIL] Image not found"; exit 1
fi
echo "[INFO] Installing modules..."
MODULES_OUT="${OUT_DIR}/modules"
rm -rf "$MODULES_OUT"; mkdir -p "$MODULES_OUT"
make "${MAKE_FLAGS[@]}" INSTALL_MOD_PATH="$MODULES_OUT" INSTALL_MOD_STRIP=1 modules_install
DURATION=$(( $(date +%s) - START ))
echo "✅ Build done in $((DURATION/60))m $((DURATION%60))s"