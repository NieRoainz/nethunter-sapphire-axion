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

# Start from a clean AnyKernel tree. Never copy the kernel build/output tree.
rm -rf "$AK_DIR" "$WORK_DIR/$ZIP_NAME"
git clone --depth=1 https://github.com/osm0sis/AnyKernel3 "$AK_DIR"
cp "$OUT_DIR/dist/Image" "$AK_DIR/Image"
cp "$WORK_DIR/config/anykernel.sh" "$AK_DIR/anykernel.sh"

# Include runtime .ko files and generated modules.* metadata only. In
# particular, do not copy build/source symlinks, object files, headers,
# intermediate outputs, or the complete kernel source tree.
STAGE="$AK_DIR/modules/lib/modules/$KREL"
mkdir -p "$STAGE"
while IFS= read -r -d '' file; do
  rel="${file#"$MODROOT"/}"
  mkdir -p "$STAGE/$(dirname "$rel")"
  cp -L "$file" "$STAGE/$rel"
done < <(find "$MODROOT" -type f -name '*.ko' -print0)
while IFS= read -r -d '' file; do
  rel="${file#"$MODROOT"/}"
  mkdir -p "$STAGE/$(dirname "$rel")"
  cp -L "$file" "$STAGE/$rel"
done < <(find "$MODROOT" -maxdepth 1 -type f -name 'modules.*' -print0)

KO_COUNT="$(find "$STAGE" -type f -name '*.ko' | wc -l)"
[ "$KO_COUNT" -gt 0 ] || { echo "[FAIL] no runtime .ko files staged"; exit 1; }
{
  echo "Kernel: Nethunter-Roains-Kernel"
  echo "Device: sapphire"
  echo "Kernel release: $KREL"
  echo "Bundled runtime modules: $KO_COUNT"
  echo "Automatic module installation: disabled (DLKM target not yet certified)"
  echo "ABI report: see out/abi-report.md in the GitHub Actions artifact"
} > "$AK_DIR/MODULE-BUNDLE-INFO.txt"

# Ensure no VCS metadata or build-only directories enter the archive.
rm -rf "$AK_DIR/.git"
cd "$AK_DIR"
zip -qr9 "$WORK_DIR/$ZIP_NAME" . -x '*/.git/*' '.git/*' '*.o' '*.a' '*.cmd' '*.d'
unzip -t "$WORK_DIR/$ZIP_NAME" >/dev/null

ZIP_BYTES="$(stat -c '%s' "$WORK_DIR/$ZIP_NAME")"
ZIP_MIB=$((ZIP_BYTES / 1024 / 1024))
echo "[INFO] Staged $KO_COUNT runtime modules; ZIP size: ${ZIP_MIB} MiB"
if [ "$ZIP_BYTES" -gt $((512 * 1024 * 1024)) ]; then
  echo "[FAIL] ZIP exceeds 512 MiB; refusing to publish oversized artifact"
  exit 1
fi
echo "ZIP=$WORK_DIR/$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "ZIP_NAME=$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Created and tested $ZIP_NAME"
