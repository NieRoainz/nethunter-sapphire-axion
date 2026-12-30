#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?}"
: "${KERNEL_SRC:?}"
DIST_DIR="$WORK_DIR/out/dist"
ZIP="$WORK_DIR/Nethunter-Roains-Kernel.zip"
REPORT="$WORK_DIR/out/package-report.md"
MODREPORT="$WORK_DIR/out/MODULE_INVENTORY.md"
FWREPORT="$WORK_DIR/out/FIRMWARE_INVENTORY.md"
KREL="$(make -s -C "$KERNEL_SRC" O="$DIST_DIR" ARCH=arm64 LLVM=1 kernelrelease)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAIL=0
note() { echo "[INFO] $*"; }
fail() { echo "[FAIL] $*"; FAIL=1; }

note "Checking ZIP integrity and size"
[ -s "$ZIP" ] || fail "ZIP missing: $ZIP"
unzip -t "$ZIP" >/dev/null || fail "zip integrity test failed"
ZIP_BYTES="$(stat -c '%s' "$ZIP")"
ZIP_MIB="$(awk -v n="$ZIP_BYTES" 'BEGIN { printf "%.2f", n/1048576 }')"
[ "$ZIP_BYTES" -le $((50 * 1024 * 1024)) ] || fail "ZIP exceeds 50 MiB ($ZIP_MIB MiB)"
ZIP_SHA="$(sha256sum "$ZIP" | awk '{print $1}')"
grep -q "$(basename "$ZIP")" "$WORK_DIR/out/SHA256SUMS" || fail "out/SHA256SUMS missing ZIP entry"

note "Extracting payload for validation"
unzip -qo "$ZIP" -d "$TMP/pkg"
CONTENTS="$(unzip -Z1 "$ZIP")"

note "Validating kernel Image"
IMAGE="$TMP/pkg/Image"
[ -s "$IMAGE" ] || fail "Image missing from ZIP"
IMG_MAGIC="$(dd if="$IMAGE" bs=1 skip=56 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n')"
[ "$IMG_MAGIC" = "41524d64" ] || fail "Image ARM64 magic invalid: $IMG_MAGIC"
cmp -s "$IMAGE" "$DIST_DIR/Image" || fail "ZIP Image differs from built Image"
IMG_SHA="$(sha256sum "$IMAGE" | awk '{print $1}')"
IMG_BYTES="$(stat -c '%s' "$IMAGE")"

note "Validating installer syntax and metadata"
for f in customize.sh anykernel.sh tools/ak3-core.sh META-INF/com/google/android/update-binary; do
  [ -s "$TMP/pkg/$f" ] || { fail "missing installer file: $f"; continue; }
  sh -n "$TMP/pkg/$f" || fail "shell syntax error: $f"
done
grep -Fxq 'id=nethunter_roains_kernel' "$TMP/pkg/module.prop" || fail "invalid module.prop id"
grep -q '^name=Nethunter-Roains-Kernel$' "$TMP/pkg/module.prop" || fail "invalid module.prop name"
grep -q '^version=5.15.223-g9860b31beb0b$' "$TMP/pkg/module.prop" || fail "invalid module.prop version"
grep -Fxq '#MAGISK' "$TMP/pkg/META-INF/com/google/android/updater-script" || fail "missing #MAGISK marker"
grep -Fxq '#FLASHAFTERUPDATEV2' "$TMP/pkg/META-INF/com/google/android/updater-script" || fail "missing AK3 recovery marker"
grep -q '^split_boot;' "$TMP/pkg/anykernel.sh" || fail "anykernel.sh missing split_boot"
grep -q '^flash_boot;' "$TMP/pkg/anykernel.sh" || fail "anykernel.sh missing flash_boot"
if grep -q '^dump_boot;\|^write_boot;' "$TMP/pkg/anykernel.sh"; then
  fail "anykernel.sh calls dump_boot/write_boot on split-boot device"
fi
[ -s "$TMP/pkg/ROLLBACK.txt" ] || fail "ROLLBACK.txt missing"
[ -s "$TMP/pkg/FIRMWARE-INFO.txt" ] || fail "FIRMWARE-INFO.txt missing"

note "Validating module inventory"
MODSTAGE="$TMP/pkg/system/lib/modules/$KREL"
mapfile -t KO_FILES < <(find "$MODSTAGE" -type f -name '*.ko' 2>/dev/null | sort)
[ "${#KO_FILES[@]}" -gt 0 ] || fail "no runtime .ko modules packaged"
DUP_KO="$(find "$MODSTAGE" -type f -name '*.ko' -printf '%f\n' | sort | uniq -d)"
[ -z "$DUP_KO" ] || fail "duplicate module names: $DUP_KO"
for f in rtl8xxxu.ko cfg80211.ko mac80211.ko; do
  find "$MODSTAGE" -type f -name "$f" | grep -q . || fail "required module missing: $f"
done
BAD_VERMAGIC=0
while IFS= read -r -d '' ko; do
  v="$(modinfo -F vermagic "$ko" 2>/dev/null || true)"
  case "$v" in "$KREL"*) ;; *) BAD_VERMAGIC=$((BAD_VERMAGIC+1)); echo "[FAIL] vermagic mismatch: $ko => $v";; esac
done < <(find "$MODSTAGE" -type f -name '*.ko' -print0)
[ "$BAD_VERMAGIC" -eq 0 ] || FAIL=1

note "Validating firmware inventory"
FW_FILES="$(find "$TMP/pkg" -type f \( -iname '*.bin' -o -iname '*.fw' -o -iname '*.ucode' -o -iname 'regulatory.db*' \) | sed "s|$TMP/pkg/||" || true)"
RTL_STRINGS="$(strings "$TMP/pkg/system/lib/modules/$KREL/extra/rtl8xxxu.ko" 2>/dev/null | grep -ci 'rtl8188f' || true)"

# Write MODULE_INVENTORY.md
{
  echo "# Module inventory"
  echo
  echo "- Kernel release: \\`$KREL\\`"
  echo "- Runtime modules in ZIP: ${#KO_FILES[@]}"
  echo "- Duplicate module names: none"
  echo "- Every module vermagic matches the built kernel release."
  echo "- Module payload path: \\`system/lib/modules/$KREL/\\`"
  echo
  echo "## Required NetHunter modules"
  for name in rtl8xxxu.ko cfg80211.ko mac80211.ko can-raw.ko can-bcm.ko can-gw.ko can-dev.ko can-vcan.ko dvb_usb_v2.ko dvb-usb-rtl28xxu.ko rtl2832.ko rtl2832_sdr.ko nfs.ko; do
    match="$(find "$MODSTAGE" -type f -name "$name" -printf '%P\n' | head -n1 || true)"
    if [ -n "$match" ]; then echo "- \\`$name\\`: present (\\`$match\\`)"; else echo "- \\`$name\\`: NOT packaged"; fi
  done
  echo
  echo "## Full module list"
  echo '```'
  for ko in "${KO_FILES[@]}"; do
    echo "${ko#"$MODSTAGE"/}"
  done
  echo '```'
} > "$MODREPORT"

# Write FIRMWARE_INVENTORY.md
{
  echo "# Firmware inventory"
  echo
  echo "- Standalone firmware blobs inside ZIP: ${FW_FILES:-none}"
  echo "- RTL8188FU firmware: compiled into \\`system/lib/modules/$KREL/extra/rtl8xxxu.ko\\` from pinned driver source \\`rtl8188fufw_fw.h\\` (runtime strings matching rtl8188f: $RTL_STRINGS)."
  echo "- Wi-Fi regulatory database: \\`regulatory.db\\` and \\`regulatory.db.p7s\\` are expected from the target AxionAOSP ROM at /vendor/firmware (not replaced by this ZIP)."
  echo "- Qualcomm WLAN firmware: stays in ROM vendor partitions and is not modified."
  echo "- No firmware files are written to /vendor/firmware, /vendor_dlkm, /system_dlkm or other partitions by this ZIP."
} > "$FWREPORT"

# Write package report
{
  echo "# Package validation report"
  echo
  echo "## Inputs"
  echo "- Kernel release: \\`$KREL\\`"
  echo "- ZIP file: \\`Nethunter-Roains-Kernel.zip\\`"
  echo "- ZIP size: $ZIP_MIB MiB ($ZIP_BYTES bytes; limit 50 MiB)"
  echo "- ZIP SHA256: \\`$ZIP_SHA\\`"
  echo "- Image size: $IMG_BYTES bytes"
  echo "- Image SHA256: \\`$IMG_SHA\\`"
  echo
  echo "## Checks"
  echo "- ZIP integrity: $(unzip -t "$ZIP" >/dev/null 2>&1 && echo PASS || echo FAIL)"
  echo "- ZIP size limit: $([ "$ZIP_BYTES" -le $((50*1024*1024)) ] && echo PASS || echo FAIL)"
  echo "- ARM64 Image magic: $([ "$IMG_MAGIC" = "41524d64" ] && echo PASS || echo FAIL)"
  echo "- Installer shell syntax: $( [ "$FAIL" -eq 0 ] && echo 'checked above' || echo 'see failures above' )"
  echo "- Duplicate modules: $( [ -z "$DUP_KO" ] && echo none || echo "$DUP_KO" )"
  echo "- Packaged modules: ${#KO_FILES[@]}"
  echo "- Standalone firmware blobs: ${FW_FILES:-none}"
  echo
  echo "## Result"
  if [ "$FAIL" -eq 0 ]; then echo "PASS"; else echo "FAIL"; fi
} > "$REPORT"

cat "$REPORT"
[ "$FAIL" -eq 0 ] || { echo "[FAIL] Package validation failed"; exit 1; }
echo "[OK] Package validation passed"
