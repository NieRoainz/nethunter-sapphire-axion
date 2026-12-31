#!/bin/bash
# RTL8188FTV/RTL8188FU Wi-Fi Module Uninstallation for Stryker

set -e

MODULE="rtl8188fu.ko"
KREL="$(uname -r)"
MODULE_PATH="/lib/modules/$KREL/extra/$MODULE"

echo "=== RTL8188FTV/RTL8188FU Module Uninstallation ==="
echo "Kernel release: $KREL"

# 1. Verify module is loaded before unloading
echo "[1/7] Checking if module is loaded..."
if lsmod | grep -q "rtl8xxxu\|rtl8188fu"; then
  echo "[INFO] Module is loaded; proceeding with unload"
  rmmod "$MODULE" 2>/dev/null || echo "[WARN] Could not rmmod module"
else
  echo "[INFO] Module not currently loaded"
fi

# 2. Remove module from persistent directory
echo "[2/7] Removing module from persistent directory..."
INSTALL_DIR="/lib/modules/$KREL/extra"
if [ -f "$INSTALL_DIR/$MODULE" ]; then
  rm -f "$INSTALL_DIR/$MODULE"
  echo "[OK] Module removed from $INSTALL_DIR/$MODULE"
else
  echo "[INFO] Module not found in $INSTALL_DIR/"
fi

# 3. Remove firmware if it was installed separately
echo "[3/7] Checking for separate firmware removal..."
if [ -f "/lib/firmware/rtl8188fufw.bin" ]; then
  rm -f "/lib/firmware/rtl8188fufw.bin"
  echo "[OK] Separate firmware removed"
else
  echo "[INFO] No separate firmware file to remove (firmware was embedded)"
fi

# 4. Run depmod to update module dependencies
echo "[4/7] Running depmod..."
if command -v depmod >/dev/null 2>&1; then
  depmod "$KREL" 2>/dev/null || echo "[WARN] depmod had issues"
  echo "[OK] depmod ran"
else
  echo "[INFO] depmod not available"
fi

# 5. Verify module is unloaded
echo "[5/7] Verifying module is unloaded..."
sleep 1
if ! lsmod | grep -q "rtl8xxxu\|rtl8188fu"; then
  echo "[PASS] Module successfully unloaded"
else
  echo "[WARN] Module may still be loaded; manual unload may be required"
fi

# 6. Verify no conflicting interfaces
echo "[6/7] Verifying no conflicting interfaces..."
if iw dev 2>/dev/null | grep -q "wlan"; then
  echo "[WARN] Wi-Fi interfaces still present; ensure internal wlan0 is unaffected"
fi

# 7. Complete
echo "[7/7] Uninstallation complete"
echo "Module: $MODULE_PATH"
echo "Kernel: $KREL"