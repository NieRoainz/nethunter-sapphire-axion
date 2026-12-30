#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?}"
: "${KERNEL_SRC:?}"
OUT_DIR="${WORK_DIR}/out"
AK_DIR="${WORK_DIR}/AnyKernel3"
ZIP_NAME="Nethunter-Roains-Kernel.zip"
KREL="$(make -s -C "$KERNEL_SRC" O="$OUT_DIR/dist" ARCH=arm64 LLVM=1 kernelrelease)"
MODROOT="$OUT_DIR/modules/lib/modules/$KREL"

# Redmi Note 13 4G has a split boot layout: boot contains the kernel,
# while init_boot contains the generic ramdisk. Prevent regression to dump_boot.
grep -q '^BLOCK=boot;' "$WORK_DIR/config/anykernel.sh"
grep -q '^IS_SLOT_DEVICE=1;' "$WORK_DIR/config/anykernel.sh"
grep -q '^split_boot;' "$WORK_DIR/config/anykernel.sh"
grep -q '^flash_boot;' "$WORK_DIR/config/anykernel.sh"
if grep -q '^dump_boot;' "$WORK_DIR/config/anykernel.sh"; then
  echo "[FAIL] split-boot target must not call dump_boot (boot has no ramdisk)"
  exit 1
fi

[ -s "$OUT_DIR/dist/Image" ] || { echo "[FAIL] kernel Image missing"; exit 1; }
[ -d "$MODROOT" ] || { echo "[FAIL] installed module tree missing: $MODROOT"; exit 1; }
[ -s "$OUT_DIR/dist/Module.symvers" ] || { echo "[FAIL] Module.symvers missing"; exit 1; }

rm -rf "$AK_DIR" "$WORK_DIR/$ZIP_NAME"
# Pin AnyKernel3 so installer behavior is reproducible.
AK3_COMMIT="41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1"
git init "$AK_DIR"
git -C "$AK_DIR" remote add origin https://github.com/osm0sis/AnyKernel3
git -C "$AK_DIR" fetch --depth=1 origin "$AK3_COMMIT"
git -C "$AK_DIR" checkout --detach FETCH_HEAD
ACTUAL_AK3_COMMIT="$(git -C "$AK_DIR" rev-parse HEAD)"
[ "$ACTUAL_AK3_COMMIT" = "$AK3_COMMIT" ] || {
  echo "[FAIL] AnyKernel3 pin mismatch: $ACTUAL_AK3_COMMIT"; exit 1;
}
cp "$OUT_DIR/dist/Image" "$AK_DIR/Image"
cp "$WORK_DIR/config/anykernel.sh" "$AK_DIR/anykernel.sh"
cp "$WORK_DIR/config/module.prop" "$AK_DIR/module.prop"
cp "$WORK_DIR/config/customize.sh" "$AK_DIR/customize.sh"
printf '#MAGISK\n' > "$AK_DIR/META-INF/com/google/android/updater-script"
sh -n "$AK_DIR/customize.sh"
grep -Fxq "id=nethunter_roains_kernel" "$AK_DIR/module.prop"
grep -Fxq "#MAGISK" "$AK_DIR/META-INF/com/google/android/updater-script"

STAGE="$AK_DIR/system/lib/modules/$KREL"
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
  echo "Installer: AnyKernel3 recovery path; boot-only kernel image; init_boot ramdisk preserved"
  echo "ABI report: see out/abi-report.md in the GitHub Actions artifact"
} > "$AK_DIR/MODULE-BUNDLE-INFO.txt"

rm -rf "$AK_DIR/.git"
cd "$AK_DIR"
zip -qr9 "$WORK_DIR/$ZIP_NAME" . -x '*/.git/*' '.git/*' '*.o' '*.a' '*.cmd' '*.d'
unzip -t "$WORK_DIR/$ZIP_NAME" >/dev/null
unzip -p "$WORK_DIR/$ZIP_NAME" META-INF/com/google/android/updater-script | grep -Fxq "#MAGISK"
for required in anykernel.sh Image module.prop customize.sh META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script tools/ak3-core.sh tools/magiskboot system/lib/modules/$KREL/modules.dep; do
  unzip -Z1 "$WORK_DIR/$ZIP_NAME" | grep -Fxq "$required" || {
    echo "[FAIL] ZIP missing required installer payload: $required"; exit 1;
  }
done
unzip -Z1 "$WORK_DIR/$ZIP_NAME" | grep -Fq "system/lib/modules/$KREL/" || {
  echo "[FAIL] ZIP missing kernel-release module directory"; exit 1;
}

ZIP_BYTES="$(stat -c '%s' "$WORK_DIR/$ZIP_NAME")"
ZIP_MIB="$(awk -v n="$ZIP_BYTES" 'BEGIN { printf "%.2f", n/1048576 }')"
echo "[INFO] Staged $KO_COUNT runtime modules; ZIP size: ${ZIP_MIB} MiB"
if [ "$ZIP_BYTES" -gt $((50 * 1024 * 1024)) ]; then
  echo "[FAIL] ZIP exceeds 50 MiB; refusing to publish oversized artifact"
  exit 1
fi
echo "ZIP=$WORK_DIR/$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "ZIP_NAME=$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Created and structurally tested $ZIP_NAME"
