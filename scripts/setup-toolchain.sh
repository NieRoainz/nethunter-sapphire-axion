#!/usr/bin/env bash
set -e
: "${WORK_DIR:=$GITHUB_WORKSPACE}"
: "${KERNEL_SRC:?}"
CLANG_VER="06092026"
CLANG_URL="https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/${CLANG_VER}/neutron-clang-${CLANG_VER}.tar.zst"
CLANG_DIR="${WORK_DIR}/prebuilts/clang/host/linux-x86/clang-${CLANG_VER}"
mkdir -p "$CLANG_DIR"
echo "[INFO] Downloading clang toolchain..."
aria2c -x16 -s16 -d /tmp -o clang.tar.zst "$CLANG_URL"
zstd -d /tmp/clang.tar.zst --stdout | tar -xf - -C "$CLANG_DIR"
rm -f /tmp/clang.tar.zst
echo "CLANG_DIR=$CLANG_DIR" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Toolchain ready: $CLANG_DIR"