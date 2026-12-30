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
VENDOR_KERNEL_SYMS="${WORK_DIR}/device/vendor-kernel-abi-symbols.txt"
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

# Load this build's exported symbols into an associative array.
declare -A SYM
while read -r crc symbol _; do
  [ -n "${symbol:-}" ] || continue
  SYM["$symbol"]="${crc,,}"
done < "$SYMVERS"

tmp="$(mktemp)"
vtmp="$(mktemp)"
ktmp="$(mktemp)"
trap 'rm -f "$tmp" "$vtmp" "$ktmp"' EXIT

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
    expected="${SYM[$symbol]:-}"
    if [ -z "$expected" ]; then
      echo "[FAIL] symbol absent from Module.symvers: $symbol ($module)"
      exit 1
    fi
    if [ "${crc,,}" != "$expected" ]; then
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

# Full vendor-module ABI check.
# device/vendor-abi-crcs.txt has every symbol CRC imported by the 340 captured
# prebuilt modules (338 vendor_dlkm + 2 system_dlkm).
# device/vendor-kernel-abi-symbols.txt marks which of those imports are
# exported by the device kernel itself (built-in vmlinux). The other imports
# are supplied by other prebuilt vendor modules on the device and must NOT be
# required from our vmlinux. Module-supplied symbols that our build also
# exports are still CRC-checked when present.
if [ ! -s "$VENDOR_CRCS" ]; then
  echo "[FAIL] vendor ABI reference map missing: $VENDOR_CRCS"; exit 1
fi
if [ ! -s "$VENDOR_KERNEL_SYMS" ]; then
  echo "[FAIL] device kernel-exported symbol list missing: $VENDOR_KERNEL_SYMS"; exit 1
fi
awk '!/^#/ && NF >= 2 { print $1 "\t" tolower($2) }' "$VENDOR_CRCS" > "$vtmp"
awk '!/^#/ && NF >= 1 { print $1 }' "$VENDOR_KERNEL_SYMS" | sort -u > "$ktmp"
declare -A VEXP
while IFS=$'\t' read -r symbol expected; do
  [ -n "${symbol:-}" ] || continue
  VEXP["$symbol"]="$expected"
done < "$vtmp"
symbols_total="${#VEXP[@]}"
kernel_symbols="$(wc -l < "$ktmp")"

kernel_ok=0
kernel_missing=0
kernel_mismatch=0
while IFS= read -r symbol; do
  [ -n "${symbol:-}" ] || continue
  expected="${VEXP[$symbol]:-}"
  if [ -z "$expected" ]; then
    echo "[FAIL] kernel-exported symbol missing from vendor CRC reference: $symbol"
    exit 1
  fi
  actual="${SYM[$symbol]:-}"
  if [ -z "$actual" ]; then
    echo "[FAIL] vendor-imported kernel symbol absent from Module.symvers: $symbol"
    kernel_missing=$((kernel_missing + 1))
  elif [ "$actual" != "$expected" ]; then
    echo "[FAIL] vendor ABI CRC mismatch: $symbol device=$expected kernel=$actual"
    kernel_mismatch=$((kernel_mismatch + 1))
  else
    kernel_ok=$((kernel_ok + 1))
  fi
done < "$ktmp"

module_skipped=0
module_ok=0
module_mismatch=0
for symbol in "${!VEXP[@]}"; do
  if grep -Fxq "$symbol" "$ktmp"; then continue; fi
  actual="${SYM[$symbol]:-}"
  if [ -z "$actual" ]; then
    module_skipped=$((module_skipped + 1))
  elif [ "${actual,,}" != "${VEXP[$symbol]}" ]; then
    echo "[FAIL] module-provided symbol CRC mismatch (also exported by build): $symbol device=${VEXP[$symbol]} kernel=$actual"
    module_mismatch=$((module_mismatch + 1))
  else
    module_ok=$((module_ok + 1))
  fi
done

if [ "$kernel_missing" -ne 0 ] || [ "$kernel_mismatch" -ne 0 ] || [ "$module_mismatch" -ne 0 ]; then
  echo "[FAIL] Vendor ABI check failed: kernel missing=$kernel_missing kernel mismatch=$kernel_mismatch module-provided mismatch=$module_mismatch"
  exit 1
fi
{
  echo "- Reference: device/vendor-abi-crcs.txt (340 captured prebuilt modules: 338 vendor_dlkm + 2 system_dlkm; $symbols_total unique imported symbols)."
  echo "- Device kernel-exported symbol list: device/vendor-kernel-abi-symbols.txt ($kernel_symbols symbols from device /proc/kallsyms, built-in vmlinux only)."
  echo "- Kernel-exported symbols required: $kernel_symbols"
  echo "- Kernel-exported symbols matched: $kernel_ok"
  echo "- Missing kernel-exported symbols: $kernel_missing"
  echo "- Kernel CRC mismatches: $kernel_mismatch"
  echo "- Module-provided imports skipped (supplied by other prebuilt modules): $module_skipped"
  echo "- Module-provided imports also exported by this build and matched: $module_ok"
  echo "- Result: PASS for all kernel-exported symbols imported by the 340 captured prebuilt ROM modules."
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
    expected="${SYM[$symbol]:-}"
    if [ -z "$expected" ]; then
      echo "[FAIL] vendor reference $vname imports kernel symbol absent from this build: $symbol"
      exit 1
    fi
    if [ "${crc,,}" != "$expected" ]; then
      echo "[FAIL] vendor reference $vname CRC mismatch: $symbol device=$crc kernel=$expected"
      exit 1
    fi
    vchecked=$((vchecked + 1))
  done < <(modprobe --dump-modversions "$vmod" 2>/dev/null || true)
  echo "- Reference module $vname: PASS ($vchecked imported symbol CRCs match)." >> "$REPORT"
  vendor_count=$((vendor_count + 1))
done < <(find "$WORK_DIR/device" -maxdepth 1 -type f -name '*.ko' -print0 2>/dev/null)

echo "[OK] Build-internal ABI checks passed; vendor kernel ABI matched $kernel_ok/$kernel_symbols kernel-exported symbols; $module_skipped imports are supplied by prebuilt modules ($vendor_count reference .ko modules)."
