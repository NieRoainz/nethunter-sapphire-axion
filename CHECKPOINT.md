# Session Checkpoint

Last updated: 2026-12-30

## Objective
Build **Nethunter-Roains-Kernel** for Redmi Note 13 4G (`sapphire`) with the pinned 5.15.223 kernel baseline.

## Final state

- Branch: `fix/abi-and-anykernel-sapphire`
- Final CI run: `52755699179` (success, 2026-12-30), commit `446ade3`
- Artifact: `Nethunter-Roains-Kernel`
- Final ZIP: `Nethunter-Roains-Kernel.zip`, 31,137,044 bytes (29.69 MiB)
- ZIP SHA256: `34bb7b84495dc99fa2a62d4876dd567c006068de97217a2270411aedbcaf945c`
- Kernel release: `5.15.223-g9860b31beb0b`
- Kernel `Image`: 40,880,640 bytes, SHA256
  `9c6333ae01fbdb3b912ed7b75e9e5d99e58e9df107eb31e873b1a72a22d210b2`
- Runtime modules in ZIP: 432; ZIP entries: 601

## ABI result

- Config seeded from captured device `/proc/config.gz`; BTF and BTF_MODULES
  kept enabled; ABI-changing options kept off.
- 340 captured prebuilt modules (338 `vendor_dlkm` + 2 `system_dlkm`) import
  3,699 unique symbols.
- 2,622 of those imports are exported by the device kernel itself:
  2,622/2,622 matched, 0 missing, 0 CRC mismatch.
- 1,077 imports are supplied by other prebuilt modules; 618 are also exported
  by this build and matched; 459 are not required from this kernel.
- Reference `cfg80211.ko`: 197/197 imported CRCs match.
- Built modules: 432; 16,559 built-module imported CRC entries match.

## Installer design

- Recovery: AnyKernel3 pinned; `BLOCK=boot; IS_SLOT_DEVICE=1; split_boot;
  flash_boot;` with pre-write boot backup.
- Magisk app: `module.prop` + `customize.sh`; validates image/device/slot,
  backs up stock boot, uses `/data/adb/magisk/magiskboot` to replace only the
  kernel in active `boot`.
- KernelSU Next app: `customize.sh` uses
  `ksud boot-patch --boot <active boot> --kernel Image --flash --kmi android13-5.15 --no-install`.
- Runtime modules under `system/lib/modules/<kernelrelease>`.
- `ROLLBACK.txt` included in the ZIP.
- Real-device read-only repack dry runs with the final Image PASSED for both
  KernelSU Next 3.4.2 and Magisk `magiskboot`.

## Validation docs

- `BUILD_REPORT.md`, `AUDIT_BEFORE_CHANGES.md`, `ABI_VALIDATION.md`,
  `INSTALLER_VALIDATION.md`, `MODULE_INVENTORY.md`,
  `FIRMWARE_INVENTORY.md`, `WIFI-MONITOR.txt`, `WORKLOG.md`, `SHA256SUMS`.

## Wi-Fi monitor and injection

- Internal WCN3988: module overlay ships WCNSS_qcom_cfg.ini with
  monitor_mode_concurrency=1; managed mode normal; adding monitor disconnects
  active STA. Internal injection not supported by Qualcomm driver. Overlay
  not yet tested on device (no flash/reboot).
- External RTL8188FU/RTL8188FTV (0bda:f179): on-device test with release
  modules on stock kernel PASSED monitor capture and injection
  (`aireplay-ng --test`: `Injection is working!`). Power-on retry patch added
  to build. FTV uses 20 MHz only.
- `WIFI-MONITOR.txt` included in ZIP and repo root; `HARDWARE_TEST.md` has
  the test evidence.

## Remaining validation (NOT TESTED)

1. Actual device flash and boot with the new kernel.
2. Loading all prebuilt vendor/system modules on the new kernel.
3. Actual Magisk app install (Magisk is not installed on the device).
4. Actual KernelSU Next app install (no flash performed).
5. Actual OrangeFox recovery install.
6. Internal Wi-Fi monitor mode after manager install + reboot.
7. On-device test with the new flashed kernel and power-on retry path.
8. CAN, SDR, NFS, Bluetooth and USB gadget hardware tests.
