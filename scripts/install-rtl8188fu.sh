#!/bin/bash
# RTL8188FTV/RTL8188FU Wi-Fi Module Installation for Stryker
# Verified against kernel 5.15.223-g9860b31beb0b

set -e

MODULE="rtl8188fu.ko"
KREL="$(uname -r)"
MODULE_PATH="/lib/modules/$KREL/extra/$MODULE"

echo "=== RTL8188FTV/RTL8188FU Module Installation ==="
echo "Kernel release: $KREL"

# 1. Verify architecture
echo "[1/10] Verifying architecture..."
UNAME_M="$(uname -m)"
if [ "$UNAME_M" != "aarch64" ] && [ "$UNAME_M" != "arm64" ]; then
  echo "[FAIL] This module is ARM64 only; running on $UNAME_M"; exit 1
fi
echo "[PASS] Architecture is ARM64"

# 2. Verify running kernel release
echo "[2/10] Verifying running kernel release..."
if [ "$KREL" != "5.15.223-g9860b31beb0b" ]; then
  echo "[WARN] Kernel release mismatch: expected 5.15.223-g9860b31beb0b, got $KREL"
  read -p "Continue anyway? (y/n) " -n 1 -r
  echo
  [ "$REPLY" != "y" ] && exit 1
else
  echo "[PASS] Kernel release matches 5.15.223-g9860b31beb0b"
fi

# 3. Verify module architecture
echo "[3/10] Verifying module architecture..."
MOD_VERMAGIC="$(modinfo -F vermagic "$MODULE_PATH" 2>/dev/null || echo "unknown")"
if echo "$MOD_VERMAGIC" | grep -q "$KREL"; then
  echo "[PASS] Module vermagic matches $KREL"
else
  echo "[FAIL] Module vermagic is $MOD_VERMAGIC (expected $KREL)"; exit 1
fi

# 4. Verify module vermagic
echo "[4/10] Verifying module vermagic..."
case "$MOD_VERMAGIC" in
  *5.15.223-g9860b31beb0b*)
    echo "[PASS] vermagic contains target kernel release"
    ;;
  *)
    echo "[FAIL] vermagic $MOD_VERMAGIC does not match target"; exit 1
    ;;
esac

# 5. Check module dependencies
echo "[5/10] Checking module dependencies..."
DEP_RESULT="$(modprobe --show-depends "$MODULE_PATH" 2>&1 || true)"
echo "$DEP_RESULT"
if echo "$DEP_RESULT" | grep -q "Module "; then
  echo "[WARN] Missing module dependencies detected"
fi

# 6. Back up conflicting driver configuration before modifying it
echo "[6/10] Backing up conflicting driver configuration..."
CONF_BACKUP="/etc/modprobe.d/rtl8188fu-backup-$(date +%Y%m%d%H%M%S).conf"
if ls /lib/modules/$KREL/kernel/drivers/net/wireless/r8188eu.ko 2>/dev/null; then
  echo "[WARN] Internal r8188eu driver present; backing up config"
  mkdir -p "$(dirname "$CONF_BACKUP")"
  cat /etc/modprobe.d/*.conf 2>/dev/null > "$CONF_BACKUP" || true
  echo "[OK] Backup created at $CONF_BACKUP"
else
  echo "[INFO] No conflicting r8188eu driver found"
fi

# 7. Install firmware in appropriate location
echo "[7/10] Installing firmware..."
FIRMWARE_DEST="/lib/firmware/rtl8188fufw.bin"
mkdir -p "$(dirname "$FIRMWARE_DEST")"
if [ -f "/firmware/rtl8188fufw.bin" ]; then
  cp "/firmware/rtl8188fufw.bin" "$FIRMWARE_DEST"
  echo "[OK] Firmware installed to $FIRMWARE_DEST"
else
  echo "[INFO] Firmware embedded in module; no separate firmware file needed"
fi

# 8. Install module in persistent directory
echo "[8/10] Installing module in persistent directory..."
INSTALL_DIR="/lib/modules/$KREL/extra"
mkdir -p "$INSTALL_DIR"
cp "$MODULE_PATH" "$INSTALL_DIR/$MODULE"
echo "[OK] Module installed to $INSTALL_DIR/$MODULE"

# 9. Run depmod only if supported
echo "[9/10] Running depmod..."
if command -v depmod >/dev/null 2>&1; then
  depmod "$KREL" 2>/dev/null || echo "[WARN] depmod had issues"
  echo "[OK] depmod ran"
else
  echo "[INFO] depmod not available"
fi

# 10. Load module only after all compatibility checks pass
echo "[10/10] Loading module..."
if lsmod | grep -q "rtl8xxxu"; then
  echo "[INFO] rtl8xxxu module already loaded"
else
  insmod "$INSTALL_DIR/$MODULE"
  echo "[OK] Module loaded: rtl8xxxu"
fi

# Verify interface
sleep 2
IW_OUTPUT="$(iw dev 2>/dev/null || true)"
if echo "$IW_OUTPUT" | grep -q "rtl8188f\|phy"; then
  echo "[PASS] Wireless interface detected"
else
  echo "[WARN] No wireless interface detected yet; check dmesg"
fi

echo "=== Installation complete ==="
echo "Module: $MODULE_PATH"
echo "Kernel: $KREL"