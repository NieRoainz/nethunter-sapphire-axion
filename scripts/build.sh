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
echo "[INFO] Building defconfig: vendor/sapphire_defconfig"
make "${MAKE_FLAGS[@]}" vendor/sapphire_defconfig
# Enable NetHunter-relevant options
./scripts/config --file "${OUT_DIR}/dist/.config" \
  --enable CONFIG_HID \
  --enable CONFIG_USB_GADGET \
  --enable CONFIG_USB_CONFIGFS \
  --enable CONFIG_USB_CONFIGFS_F_HID \
  --enable CONFIG_NETFILTER \
  --enable CONFIG_NETFILTER_ADVANCED \
  --enable CONFIG_IP_NF_IPTABLES \
  --enable CONFIG_IP6_NF_IPTABLES \
  --enable CONFIG_BRIDGE_NETFILTER \
  --enable CONFIG_NF_TABLES \
  --enable CONFIG_WIRELESS \
  --enable CONFIG_CFG80211 \
  --enable CONFIG_MAC80211 \
  --enable CONFIG_PACKET \
  --enable CONFIG_TUN \
  --enable CONFIG_VETH \
  --enable CONFIG_BRIDGE \
  --enable CONFIG_VLAN_8021Q \
  --enable CONFIG_NF_NAT \
  --enable CONFIG_IP_NF_NAT \
  --enable CONFIG_IP_NF_TARGET_MASQUERADE \
  --enable CONFIG_NET_SCHED \
  --enable CONFIG_NET_SCH_HTB \
  --enable CONFIG_NET_SCH_HFSC \
  --enable CONFIG_NET_CLS_U32 \
  --enable CONFIG_NET_EMATCH \
  --enable CONFIG_NET_CLS_ACT \
  --enable CONFIG_NET_ACT_POLICE \
  --enable CONFIG_BT \
  --enable CONFIG_BT_RFCOMM \
  --enable CONFIG_BT_HIDP \
  2>&1 | tail -20 || true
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