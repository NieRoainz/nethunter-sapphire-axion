#!/usr/bin/env bash
set -euo pipefail

UPDATE_BINARY="\${1:?usage: patch-anykernel-sukisu.sh <AnyKernel3 update-binary>}"
[ -f "$UPDATE_BINARY" ] || { echo "[FAIL] AnyKernel3 update-binary missing"; exit 1; }

python3 - "$UPDATE_BINARY" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()

needle = '''    else;
      ui_print "Magisk/KernelSU installation not found. Skipped!";
    fi;
'''

replacement = '''    elif [ -x /data/adb/ksud ] || [ -x /data/adb/ksu/bin/ksud ]; then
      # SukiSU-Ultra exposes the KernelSU-compatible ksud daemon and uses
      # /data/adb/modules_update for staged module activation.
      ui_print " " "SukiSU/ksud detected; staging systemless kernel module...";
      umask=$(umask);
      umask 022;
      moddir=/data/adb/modules_update/ak3-helper;
      rm -rf "$moddir";
      mkdir -p "$moddir";
      cp -rLf * "$moddir";
      dump_moduleinfo "$moddir/module.prop";
      dump_moduleremover "$moddir/post-fs-data.sh";
      cp -f "$AKHOME/vertmp" "$moddir/version";
      touch "$moddir/update";
      /system/bin/chcon -hR "u:object_r:system_file:s0" "$moddir";
      umask "$umask";
    else;
      ui_print "Magisk/KernelSU/SukiSU installation not found. Skipped!";
    fi;
'''

count = text.count(needle)
if count != 1:
    raise SystemExit(f"[FAIL] Expected exactly one AnyKernel3 module-detection anchor; found {count}")
text = text.replace(needle, replacement, 1)

required = [
    '[ -x /data/adb/ksud ]',
    '[ -x /data/adb/ksu/bin/ksud ]',
    '/data/adb/modules_update/ak3-helper',
    'SukiSU/ksud detected',
]
for token in required:
    if token not in text:
        raise SystemExit(f"[FAIL] SukiSU installer patch missing token: {token}")

path.write_text(text)
PY

sh -n "$UPDATE_BINARY"
echo "[OK] SukiSU/ksud systemless module staging patch applied and syntax-checked"
