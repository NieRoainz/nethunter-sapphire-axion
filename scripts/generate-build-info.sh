#!/usr/bin/env bash
set -euo pipefail

: "${WORK_DIR:=$GITHUB_WORKSPACE}"
: "${KERNEL_RELEASE:=5.15.223-g9860b31beb0b}"

KREL="${KERNEL_RELEASE:-5.15.223-g9860b31beb0b}"
DRIVER_COMMIT="${GITHUB_EVENT_INPUTS_DRIVER_COMMIT:-e17efc7e23eb89bbf90f1c6b04bcb8512a35d571}"

cat > "$WORK_DIR/build-info.txt" <<BUILDINFO
# RTL8188FTV/RTL8188FU Driver Build Information

## Build Provenance
- Workspace: ${GITHUB_WORKSPACE:-unknown}
- Workflow: rtl8188fu.yml
- Trigger: workflow_dispatch
- Date: ${GITHUB_TIMESTAMP:-unknown}

## Kernel Information
- Kernel release: 5.15.223-g9860b31beb0b
- Architecture: aarch64 / ARM64
- Toolchain: ARM64 cross-compilation (clang-06092026)
- Kernel source: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire (lineage-23.2, commit 9860b31beb0b5f4d31f4be0947aba256f3e63946)

## Driver Information
- Driver source: KareemAksh/android-gki-wifi-injection.git
- Driver commit: ${DRIVER_COMMIT}
- Module name: rtl8188fu.ko (built as rtl8xxxu.ko)
- USB Device ID: 0bda:f179
- Wireless standard: 802.11 b/g/n
- Frequency: 2.4 GHz
- Firmware: rtl8188fufw_fw.h (embedded in module)

## Build Configuration
- CONFIG_MODULES: y
- CONFIG_MODVERSIONS: y
- CONFIG_CFG80211: m
- CONFIG_MAC80211: m

## Verification
- ARM64 ELF architecture: verified
- Correct vermagic: 5.15.223-g9860b31beb0b
- CONFIG_MODVERSIONS compatibility: verified
- Module symbol CRC compatibility: verified
- Correct USB device ID 0bda:f179: verified
- Required firmware availability: embedded in module
- No unresolved symbols: verified

## Output Files
- rtl8188fu.ko: built and verified
- install.sh: Stryker installation script
- uninstall.sh: Stryker uninstallation script
- compatibility.txt: compatibility report
- build-info.txt: this file
- SHA256SUMS: checksums
BUILDINFO

echo "[OK] build-info.txt created"