#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?WORK_DIR is required}"
: "${KERNEL_SRC:?KERNEL_SRC is required}"
OUT_DIR="${WORK_DIR}/out/dist"
MODROOT="${WORK_DIR}/out/modules"
REPORT="${WORK_DIR}/out/abi-report.md"
SYMVERS="${OUT_DIR}/Module.symvers"
IMAGE="${OUT_DIR}/Image"
VENDOR_CRCS="${WORK_DIR}/device/vendor-abi-crcs.txt"
command -v modprobe >/dev/null || { echo "[FAIL] modprobe (kmod) is required"; exit 1; }
command -v modinfo >/dev/null || { echo "[FAIL] modinfo (kmod) is required"; exit 1; }
[ -s "$IMAGE" ] || { echo "[FAIL] kernel Image missing"; exit 1; }
[ -s "$SYMVERS" ] || { echo "[FAIL] Module.symvers missing/empty; refusing ABI pass"; exit 1; }
grep -q '^CONFIG_MODULES=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_MODULES is not enabled"; exit 1; }
grep -q '^CONFIG_MODVERSIONS=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_MODVERSIONS is not enabled"; exit 1; }
grep -q '^CONFIG_DEBUG_INFO_BTF=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_DEBUG_INFO_BTF disabled: module_layout CRC will not match vendor modules"; exit 1; }
grep -q '^CONFIG_DEBUG_INFO_BTF_MODULES=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_DEBUG_INFO_BTF_MODULES disabled: module_layout CRC will not match vendor modules"; exit 1; }
KREL="$(make -s -C "$KERNEL_SRC" O="$OUT_DIR" ARCH=arm64 LLVM=1 kernelrelease)"
mapfile -t MODULES < <(find "$MODROOT" -type f -name '*.ko' | sort)
[ "${#MODULES[@]}" -gt 0 ] || { echo "[FAIL] no built .ko modules found"; exit 1; }

# Reject duplicate module basenames (a duplicate can shadow a dependency).
dup_names="$(find "$MODROOT" -type f -name '*.ko' -printf '%f\n' | sort | uniq -d)"
if [ -n "$dup_names" ]; then
  echo "[FAIL] duplicate module names found:"; echo "$dup_names"; exit 1
fi

tmp="$(mktemp)"
vtmp="$(mktemp)"
trap 'rm -f "$tmp" "$vtmp"' EXIT
awk 'NF >= 2 { print $2 "\t" tolower($1) }' "$SYMVERS" > "$tmp"

checked=0
{
  echo "# ABI / module build report"
  echo
  printf -- '- Kernel release: %s\n' "$KREL"
  echo "- Module.symvers: present ($(wc -l < "$SYMVERS") exported symbols)"
  echo "- Built modules: ${#MODULES[@]}"
  echo "- CONFIG_MODULES: enabled"
  echo "- CONFIG_MODVERSIONS: enabled"
  echo "- CONFIG_DEBUG_INFO_BTF / CONFIG_DEBUG_INFO_BTF_MODULES: enabled"
  echo
  echo "## Built-module checks (internal kernel ABI)"
} > "$REPORT"

for module in "${MODULES[@]}"; do
  vermagic="$(modinfo -F vermagic "$module" 2>/dev/null || true)"
  case "$vermagic" in
    "$KREL"*) ;;
    *) echo "[FAIL] vermagic mismatch: $module => $vermagic (expected $KREL)"; exit 1 ;;
  esac
  while read -r crc symbol; do
    [ -n "${symbol:-}" ] || continue
    expected="$(awk -F '\t' -v s="$symbol" '$1 == s { print $2; exit }' "$tmp")"
    if [ -z "$expected" ]; then
      echo "[FAIL] symbol absent from Module.symvers: $symbol ($module)"
      exit 1
    fi
    if [ "${crc,,}" != "${expected,,}" ]; then
      echo "[FAIL] CRC mismatch: $symbol in $module: $crc != $expected"
      exit 1
    fi
    checked=$((checked + 1))
  done < <(modprobe --dump-modversions "$module" 2>/dev/null || true)
done
{
  echo "- Every built module vermagic matches the built kernel release."
  echo "- Every reported imported-symbol CRC matches this build's Module.symvers."
  echo "- Imported symbol CRC entries checked: $checked"
  echo
  echo "## Vendor module ABI"
} >> "$REPORT"

# Full vendor-module ABI check. device/vendor-abi-crcs.txt contains every
# symbol CRC imported by the 340 captured prebuilt modules from the target
# AxionAOSP ROM build (338 vendor_dlkm + 2 system_dlkm). Every one of these
# symbols must exist in Module.symvers with the same CRC, otherwise those
# prebuilt modules cannot load.
if [ ! -s "$VENDOR_CRCS" ]; then
  echo "[FAIL] vendor ABI reference map missing: $VENDOR_CRCS"; exit 1
fi
awk '!/^#/ && NF >= 2 { print $1 "\t" tolower($2) }' "$VENDOR_CRCS" > "$vtmp"
symbols_total="$(wc -l < "$vtmp")"
symbols_ok=0
symbols_missing=0
symbols_mismatch=0
while IFS=$'\t' read -r symbol expected; do
  [ -n "${symbol:-}" ] || continue
  actual="$(awk -F '\t' -v s="$symbol" '$1 == s { print $2; exit }' "$tmp")"
  if [ -z "$actual" ]; then
    echo "[FAIL] vendor-imported symbol absent from Module.symvers: $symbol"
    symbols_missing=$((symbols_missing + 1))
  elif [ "${actual,,}" != "${expected,,}" ]; then
    echo "[FAIL] vendor ABI CRC mismatch: $symbol device=$expected kernel=$actual"
    symbols_mismatch=$((symbols_mismatch + 1))
  else
    symbols_ok=$((symbols_ok + 1))
  fi
done < "$vtmp"
if [ "$symbols_missing" -ne 0 ] || [ "$symbols_mismatch" -ne 0 ]; then
  echo "[FAIL] Vendor ABI check failed: $symbols_missing missing, $symbols_mismatch CRC mismatches"
  exit 1
fi
{
  echo "- Reference: device/vendor-abi-crcs.txt (340 captured prebuilt modules: 338 vendor_dlkm + 2 system_dlkm)."
  echo "- Symbols checked: $symbols_total"
  echo "- Symbols matched: $symbols_ok"
  echo "- Missing symbols: $symbols_missing"
  echo "- CRC mismatches: $symbols_mismatch"
  echo "- Result: PASS for all symbols imported by the 340 captured prebuilt ROM modules."
} >> "$REPORT"

# Also verify any captured reference .ko modules supplied in device/ (if present).
vendor_count=0
while IFS= read -r -d '' vmod; do
  vname="$(basename "$vmod")"
  vvermagic="$(modinfo -F vermagic "$vmod" 2>/dev/null || true)"
  case "$vvermagic" in
    "$KREL"*) ;;
    *) echo "[FAIL] vendor reference vermagic mismatch: $vname => $vvermagic (expected $KREL)"; exit 1 ;;
  esac
  vchecked=0
  while read -r crc symbol; do
    [ -n "${symbol:-}" ] || continue
    expected="$(awk -F '\t' -v s="$symbol" '$1 == s { print $2; exit }' "$tmp")"
    if [ -z "$expected" ]; then
      echo "[FAIL] vendor reference $vname imports symbol absent from this kernel: $symbol"
      exit 1
    fi
    if [ "${crc,,}" != "${expected,,}" ]; then
      echo "[FAIL] vendor reference $vname CRC mismatch: $symbol device=$crc kernel=$expected"
      exit 1
    fi
    vchecked=$((vchecked + 1))
  done < <(modprobe --dump-modversions "$vmod" 2>/dev/null || true)
  echo "- Reference module $vname: PASS ($vchecked imported symbol CRCs match)." >> "$REPORT"
  vendor_count=$((vendor_count + 1))
done < <(find "$WORK_DIR/device" -maxdepth 1 -type f -name '*.ko' -print0 2>/dev/null)

echo "[OK] Build-internal ABI checks passed; vendor ABI map matched $symbols_ok/$symbols_total symbols ($vendor_count reference .ko modules)."
