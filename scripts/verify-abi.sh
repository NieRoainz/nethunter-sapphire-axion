#!/usr/bin/env bash
set -euo pipefail
: "${WORK_DIR:?WORK_DIR is required}"
: "${KERNEL_SRC:?KERNEL_SRC is required}"
OUT_DIR="${WORK_DIR}/out/dist"
MODROOT="${WORK_DIR}/out/modules"
REPORT="${WORK_DIR}/out/abi-report.md"
SYMVERS="${OUT_DIR}/Module.symvers"
IMAGE="${OUT_DIR}/Image"
command -v modprobe >/dev/null || { echo "[FAIL] modprobe (kmod) is required"; exit 1; }
command -v modinfo >/dev/null || { echo "[FAIL] modinfo (kmod) is required"; exit 1; }
[ -s "$IMAGE" ] || { echo "[FAIL] kernel Image missing"; exit 1; }
[ -s "$SYMVERS" ] || { echo "[FAIL] Module.symvers missing/empty; refusing ABI pass"; exit 1; }
grep -q '^CONFIG_MODULES=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_MODULES is not enabled"; exit 1; }
grep -q '^CONFIG_MODVERSIONS=y$' "$OUT_DIR/.config" || { echo "[FAIL] CONFIG_MODVERSIONS is not enabled"; exit 1; }
KREL="$(make -s -C "$KERNEL_SRC" O="$OUT_DIR" ARCH=arm64 LLVM=1 kernelrelease)"
mapfile -t MODULES < <(find "$MODROOT" -type f -name '*.ko' | sort)
[ "${#MODULES[@]}" -gt 0 ] || { echo "[FAIL] no built .ko modules found"; exit 1; }
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
awk 'NF >= 2 { print $2 "\t" tolower($1) }' "$SYMVERS" > "$tmp"
checked=0
{
  echo "# ABI / module build report"
  echo
  printf -- '- Kernel release: %s\n' "$KREL"
  echo "- Module.symvers: present"
  echo "- Built modules: ${#MODULES[@]}"
  echo "- CONFIG_MODVERSIONS: enabled"
  echo
  echo "## Module checks"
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
  echo "- Imported symbol CRC entries checked: $checked"
  echo "- Every built module vermagic matches the built kernel release."
  echo "- Every reported imported-symbol CRC matches this build's Module.symvers."
  echo
  if [ -n "${VENDOR_MODULES_DIR:-}" ] && [ -d "$VENDOR_MODULES_DIR" ]; then
    echo "## Vendor module reference"
    echo "Vendor module directory supplied: $VENDOR_MODULES_DIR"
    echo "NOTE: a vendor compatibility result requires the exact vendor .ko files from the same target ROM and a comparison against this kernel's exported symbol CRCs. This script does not certify vendor modules merely from vermagic."
  else
    echo "## Vendor ABI status"
    echo "NOT CERTIFIED: exact target-ROM vendor .ko reference files were not supplied to this workflow."
  fi
} >> "$REPORT"
echo "[OK] Build-internal ABI checks passed; vendor ABI remains unverified without reference modules."
