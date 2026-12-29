#!/usr/bin/env bash
set -e
: "${WORK_DIR:?}"
: "${KERNEL_SRC:?}"
OUT_DIR="${WORK_DIR}/out"
AK_DIR="${WORK_DIR}/AnyKernel3"
rm -rf "$AK_DIR"
git clone --depth=1 https://github.com/osm0sis/AnyKernel3 "$AK_DIR"
cp "${OUT_DIR}/dist/Image" "$AK_DIR/Image"
# use our configured AnyKernel3 script instead of the upstream example
cp "${WORK_DIR}/config/anykernel.sh" "$AK_DIR/anykernel.sh"
# copy modules
MODS="${OUT_DIR}/modules"
mkdir -p "$AK_DIR/modules"
if [ -d "$MODS" ]; then
  find "$MODS" -name '*.ko' -exec cp {} "$AK_DIR/modules/" \; 2>/dev/null || true
fi
cd "$AK_DIR"
ZIP_NAME="Nethunter-Roains-Kernel.zip"
zip -r9 "${WORK_DIR}/${ZIP_NAME}" . -x "*.git*" >/dev/null
echo "ZIP=${WORK_DIR}/${ZIP_NAME}" >> "${GITHUB_ENV:-/dev/null}"
echo "ZIP_NAME=${ZIP_NAME}" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Packed ${ZIP_NAME}"