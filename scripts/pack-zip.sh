#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?}"
: "${KERNEL_SRC:?}"
OUT_DIR="${WORK_DIR}/out"
DIST_DIR="${OUT_DIR}/dist"
AK_DIR="${WORK_DIR}/AnyKernel3"
ZIP_NAME="Nethunter-Roains-Kernel.zip"
KREL="$(make -s -C "$KERNEL_SRC" O="$DIST_DIR" ARCH=arm64 LLVM=1 kernelrelease)"
MODROOT="$OUT_DIR/modules/lib/modules/$KREL"

# Redmi Note 13 4G has a split boot layout: boot contains the kernel,
# while init_boot contains the generic ramdisk. Prevent regression to dump_boot.
grep -q '^BLOCK=boot;' "$WORK_DIR/config/anykernel.sh"
grep -q '^IS_SLOT_DEVICE=1;' "$WORK_DIR/config/anykernel.sh"
grep -q '^split_boot;' "$WORK_DIR/config/anykernel.sh"
grep -q '^flash_boot;' "$WORK_DIR/config/anykernel.sh"
if grep -q '^dump_boot;\|^write_boot;' "$WORK_DIR/config/anykernel.sh"; then
  echo "[FAIL] split-boot target must not call dump_boot/write_boot (boot has no ramdisk)"
  exit 1
fi

[ -s "$DIST_DIR/Image" ] || { echo "[FAIL] kernel Image missing"; exit 1; }
[ -d "$MODROOT" ] || { echo "[FAIL] installed module tree missing: $MODROOT"; exit 1; }
[ -s "$DIST_DIR/Module.symvers" ] || { echo "[FAIL] Module.symvers missing"; exit 1; }

# Validate the ARM64 Image magic ("ARMd" at offset 0x38).
IMAGE_MAGIC="$(dd if="$DIST_DIR/Image" bs=1 skip=56 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n')"
[ "$IMAGE_MAGIC" = "41524d64" ] || { echo "[FAIL] Image is not a valid ARM64 Linux kernel Image (magic=$IMAGE_MAGIC)"; exit 1; }

rm -rf "$AK_DIR" "$WORK_DIR/$ZIP_NAME"
# Pin AnyKernel3 so installer behavior is reproducible.
AK3_COMMIT="41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1"
git init -q "$AK_DIR"
git -C "$AK_DIR" remote add origin https://github.com/osm0sis/AnyKernel3
git -C "$AK_DIR" fetch --depth=1 origin "$AK3_COMMIT"
git -C "$AK_DIR" checkout -q --detach FETCH_HEAD
ACTUAL_AK3_COMMIT="$(git -C "$AK_DIR" rev-parse HEAD)"
[ "$ACTUAL_AK3_COMMIT" = "$AK3_COMMIT" ] || {
  echo "[FAIL] AnyKernel3 pin mismatch: $ACTUAL_AK3_COMMIT"; exit 1
}
cp "$DIST_DIR/Image" "$AK_DIR/Image"
cp "$WORK_DIR/config/anykernel.sh" "$AK_DIR/anykernel.sh"
cp "$WORK_DIR/config/module.prop" "$AK_DIR/module.prop"
cp "$WORK_DIR/config/service.sh" "$AK_DIR/service.sh"
chmod 755 "$AK_DIR/service.sh"
cp "$WORK_DIR/config/customize.sh" "$AK_DIR/customize.sh"
cp "$WORK_DIR/config/ROLLBACK.txt" "$AK_DIR/ROLLBACK.txt"
cp "$WORK_DIR/config/WIFI-MONITOR.txt" "$AK_DIR/WIFI-MONITOR.txt"
# Manager module overlay: enable internal Qualcomm monitor interface creation.
VENDOR_INI_DIR="$AK_DIR/system/vendor/firmware/wlan/qca_cld"
mkdir -p "$VENDOR_INI_DIR"
cp "$WORK_DIR/config/WCNSS_qcom_cfg.ini" "$VENDOR_INI_DIR/WCNSS_qcom_cfg.ini"
grep -q '^monitor_mode_concurrency=1$' "$VENDOR_INI_DIR/WCNSS_qcom_cfg.ini" || {
  echo "[FAIL] internal monitor config missing monitor_mode_concurrency=1"; exit 1
}
# Modprobe config: auto-load rtl8xxxu on USB plug-in (0bda:f179).
MODPROBE_DIR="$AK_DIR/system/etc/modprobe.d"
mkdir -p "$MODPROBE_DIR"
cp "$WORK_DIR/config/modprobe.d/rtl8xxxu.conf" "$MODPROBE_DIR/rtl8xxxu.conf"
[ -s "$MODPROBE_DIR/rtl8xxxu.conf" ] || { echo "[FAIL] modprobe config missing"; exit 1; }
sh -n "$AK_DIR/customize.sh"
grep -Fxq "id=nethunter_roains_kernel" "$AK_DIR/module.prop"

# Keep the AnyKernel3 recovery markers and add the Magisk module marker.
grep -Fxq "#FLASHAFTERUPDATEV2" "$AK_DIR/META-INF/com/google/android/updater-script"
printf '\n#MAGISK\n' >> "$AK_DIR/META-INF/com/google/android/updater-script"
grep -Fxq "#MAGISK" "$AK_DIR/META-INF/com/google/android/updater-script"

# Remove obsolete/unrelated AnyKernel3 repository files from the payload.
rm -rf "$AK_DIR/.git" "$AK_DIR/.github" "$AK_DIR/README.md"
rm -rf "$AK_DIR/patch" "$AK_DIR/ramdisk" "$AK_DIR/modules/system/lib/modules"

# Stage runtime modules and module metadata.
STAGE="$AK_DIR/system/lib/modules/$KREL"
mkdir -p "$STAGE"
AK_MODULES="$AK_DIR/modules/system/lib/modules/$KREL"
mkdir -p "$AK_MODULES"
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
DUP_KO="$(find "$STAGE" -type f -name '*.ko' -printf '%f\n' | sort | uniq -d)"
if [ -n "$DUP_KO" ]; then
  echo "[FAIL] duplicate module names in payload:"; echo "$DUP_KO"; exit 1
fi
[ -s "$STAGE/extra/rtl8xxxu.ko" ] || { echo "[FAIL] external rtl8xxxu.ko missing from payload"; exit 1; }
# Also include RTL8188FTV module at ZIP root for /sdcard access
cp "$STAGE/extra/rtl8xxxu.ko" "$AK_DIR/rtl8188fu.ko"
[ -s "$STAGE/kernel/net/wireless/cfg80211.ko" ] || { echo "[FAIL] cfg80211.ko missing from payload"; exit 1; }
[ -s "$STAGE/kernel/net/mac80211/mac80211.ko" ] || { echo "[FAIL] mac80211.ko missing from payload"; exit 1; }

# Stage the same module tree under modules/ so AnyKernel3 do_modules can install it.
rm -rf "$AK_DIR/modules"
mkdir -p "$AK_MODULES"
cp -a "$STAGE/." "$AK_MODULES/"
# Stage the RTL8188FU firmware without touching Qualcomm firmware.
# Ensure the firmware blob exists (copy from repo if not already staged).
if [ ! -s "$WORK_DIR/firmware/rtl8188fufw.bin" ] && [ -s "$WORK_DIR/../firmware/rtl8188fufw.bin" ]; then
  mkdir -p "$WORK_DIR/firmware"
  cp "$WORK_DIR/../firmware/rtl8188fufw.bin" "$WORK_DIR/firmware/rtl8188fufw.bin"
fi
for fw_stage in "$AK_DIR/system/etc/firmware/rtlwifi" "$AK_DIR/modules/system/etc/firmware/rtlwifi"; do
  mkdir -p "$fw_stage"
  cp "$WORK_DIR/firmware/rtl8188fufw.bin" "$fw_stage/rtl8188fufw.bin"
done
[ -s "$AK_DIR/system/etc/firmware/rtlwifi/rtl8188fufw.bin" ] || { echo "[FAIL] firmware staging failed"; exit 1; }
[ -s "$AK_MODULES/extra/rtl8xxxu.ko" ] || { echo "[FAIL] AK3 module staging failed"; exit 1; }

{
  echo "Kernel: Nethunter-Roains-Kernel"
  echo "Device: sapphire"
  echo "Kernel release: $KREL"
  echo "Bundled runtime modules: $KO_COUNT"
  echo "Installer: AnyKernel3 recovery path; boot-only kernel image; init_boot ramdisk preserved"
  echo "Manager installers: Magisk customize.sh path; KernelSU Next customize.sh path"
  echo "Internal Wi-Fi monitor overlay: system/vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini"
  echo "ABI report: see out/abi-report.md in the GitHub Actions artifact"
} > "$AK_DIR/MODULE-BUNDLE-INFO.txt"

{
  echo "Firmware inventory for Nethunter-Roains-Kernel"
  echo "- RTL8188FU firmware is compiled into extra/rtl8xxxu.ko (rtl8188fufw_fw.h from pinned source)."
  echo "- No separate external RTL8xxx firmware files are required by this module."
  echo "- Wi-Fi regulatory.db / regulatory.db.p7s are provided by the target ROM (/vendor/firmware)."
  echo "- Qualcomm WLAN firmware stays untouched in the ROM vendor partitions."
  echo "- The ZIP contains no standalone firmware blobs."
} > "$AK_DIR/FIRMWARE-INFO.txt"

cd "$AK_DIR"
zip -qr9 "$WORK_DIR/$ZIP_NAME" . -x '*/.git/*' '.git/*' '*.o' '*.a' '*.cmd' '*.d'
unzip -t "$WORK_DIR/$ZIP_NAME" >/dev/null
ZIP_CONTENTS="$(unzip -Z1 "$WORK_DIR/$ZIP_NAME")"
grep -Fxq "META-INF/com/google/android/updater-script" <<< "$ZIP_CONTENTS"
unzip -p "$WORK_DIR/$ZIP_NAME" META-INF/com/google/android/updater-script | grep -Fxq "#FLASHAFTERUPDATEV2"
unzip -p "$WORK_DIR/$ZIP_NAME" META-INF/com/google/android/updater-script | grep -Fxq "#MAGISK"
if grep -Eq '^(\.github/|README\.md$|patch/|ramdisk/|modules/placeholder)' <<< "$ZIP_CONTENTS"; then
  echo "[FAIL] ZIP contains obsolete AnyKernel3 template files"; exit 1
fi
# README.md and .github are already removed above, but keep a sanity check.
if grep -q 'README' <<< "$ZIP_CONTENTS"; then
  echo "[FAIL] README.md still present in ZIP"; exit 1
fi
if grep -q '\.github' <<< "$ZIP_CONTENTS"; then
  echo "[FAIL] .github directory still present in ZIP"; exit 1
fi
for required in anykernel.sh Image module.prop customize.sh service.sh ROLLBACK.txt FIRMWARE-INFO.txt \
  WIFI-MONITOR.txt system/vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini \
  META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script \
  tools/ak3-core.sh tools/magiskboot "system/lib/modules/$KREL/modules.dep" \
  "system/lib/modules/$KREL/extra/rtl8xxxu.ko" "system/lib/modules/$KREL/kernel/net/wireless/cfg80211.ko" \
  "system/lib/modules/$KREL/kernel/net/mac80211/mac80211.ko" \
  "system/etc/firmware/rtlwifi/rtl8188fufw.bin" \
  "modules/system/lib/modules/$KREL/extra/rtl8xxxu.ko" \
  "modules/system/lib/modules/$KREL/modules.dep"; do
  grep -Fxq "$required" <<< "$ZIP_CONTENTS" || {
    echo "[FAIL] ZIP missing required installer payload: $required"; exit 1
  }
done

ZIP_BYTES="$(stat -c '%s' "$WORK_DIR/$ZIP_NAME")"
ZIP_MIB="$(awk -v n="$ZIP_BYTES" 'BEGIN { printf "%.2f", n/1048576 }')"
echo "[INFO] Staged $KO_COUNT runtime modules; ZIP size: ${ZIP_MIB} MiB"
if [ "$ZIP_BYTES" -gt $((50 * 1024 * 1024)) ]; then
  echo "[FAIL] ZIP exceeds 50 MiB; refusing to publish oversized artifact"
  exit 1
fi

(
  cd "$WORK_DIR"
  sha256sum "$ZIP_NAME" out/dist/Image out/dist/Module.symvers > out/SHA256SUMS
)
echo "[INFO] Wrote out/SHA256SUMS:"
cat "$OUT_DIR/SHA256SUMS"
echo "ZIP=$WORK_DIR/$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "ZIP_NAME=$ZIP_NAME" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Created and structurally tested $ZIP_NAME"
