#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PATCH="$ROOT/scripts/patch-anykernel-sukisu.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Fixture mirrors the exact fallback line in pinned AnyKernel3 commit
# 41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1.
cat > "$TMP/update-binary" <<'EOF'
#!/sbin/sh
do_modules() {
  if [ -d /data/adb/magisk ] && [ -f "$AKHOME/magisk_patched" ]; then
    ui_print "Magisk detected";
  elif [ -d /data/data/me.weishu.kernelsu ] && [ -f "$AKHOME/kernelsu_patched" ]; then
    ui_print "KernelSU detected";
  else
    ui_print "Magisk/KernelSU installation not found. Skipped!";
  fi;
}
EOF

bash "$PATCH" "$TMP/update-binary"
sh -n "$TMP/update-binary"
grep -Fq '[ -x /data/adb/ksud ]' "$TMP/update-binary"
grep -Fq '[ -x /data/adb/ksu/bin/ksud ]' "$TMP/update-binary"
grep -Fq '/data/adb/modules_update/ak3-helper' "$TMP/update-binary"
grep -Fq 'SukiSU/ksud detected' "$TMP/update-binary"
grep -Fq 'Magisk/KernelSU/SukiSU installation not found. Skipped!' "$TMP/update-binary"

# Fail closed if upstream AnyKernel3 changes its unique fallback anchor.
cat > "$TMP/bad-update-binary" <<'EOF'
#!/sbin/sh
echo "upstream changed"
EOF
if bash "$PATCH" "$TMP/bad-update-binary" >/dev/null 2>&1; then
  echo "[FAIL] patch unexpectedly accepted an unknown AnyKernel3 layout"
  exit 1
fi
echo "[OK] SukiSU installer patch regression tests passed"
