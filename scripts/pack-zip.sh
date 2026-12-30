#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?}"
: "${KERNEL_SRC:?}"
OUT_DIR="${WORK_DIR}/out"
AK_DIR="${WORK_DIR}/AnyKernel3"
ZIP_NAME="Nethunter-Roains-Kernel.zip"
KREL="$(make -s -C "$KERNEL_SRC" O="$OUT_DIR/dist" ARCH=arm64 LLVM=1 kernelrelease)"
MODROOT="$OUT_DIR/modules/lib/modules/$KREL"
[ -s "$OUT_DIR/dist/Image" ] || { echo "[FAIL] kernel Image missing"; exit 1; }
[ -d "$MODROOT" ] || { echo "[FAIL] installed module tree missing: $MODROOT"; exit 1; }
[ -s "$OUT_DIR/dist/Module.symvers" ] || { echo "[FAIL] Module.symvers missing"; exit 1; }
rm -rf "$AK_DIR"
git clone --depth=1 https://github.com/osm0sis/AnyKernel3 "$AK_DIR"
cp "$OUT_DIR/dist/Image" "$AK_DIR/Image"
cp "$WORK_DIR/config/anykernel.sh" "$AK_DIR/anykernel.sh"
# Keep module paths intact. They are bundled for inspection/manual ROM-specific
# integration; AnyKernel automatic module deployment intentionally remains off.
mkdir -p "$AK_DIR/modules/lib/modules"
cp -a "$MODROOT" "$AK_DIR/modules/lib/modules/"
{
  echo "Kernel: Nethunter-Roains-Kernel"
  echo "Device: sapphire"
  echo "Kernel release: $KREL"
  echo "Module install path in archive: modules/lib/modules/$KREL/"
  echo "Automatic module installation: disabled (DLKM target not yet certified)"
  echo "ABI report: see out/abi-report.md in the GitHub Actions artifact"
} > "$AK_DIR/MODULE-BUNDLE-INFO.txt"
cd "$AK_DIR"
zip -qr9 "$WORK_DIR/$ZIP_NAME" . -x "*.git*"
unzip -t "$WORK_DIR/$ZIP_NAME" >/dev/null
echo "ZIP=$WORK_DIR/$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "ZIP_NAME=$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Created and tested $ZIP_NAME"
