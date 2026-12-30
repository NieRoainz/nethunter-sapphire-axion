# Session Checkpoint

Last updated: 2026-12-30

## Objective
Build **Nethunter-Roains-Kernel** for Redmi Note 13 4G (`sapphire`) with the pinned 5.15.223 kernel baseline.

## Final state

- Branch: `fix/abi-and-anykernel-sapphire`
- Final CI run: `52743338362` (success, 2026-12-30), commit `10fbc04`
- Artifact: `Nethunter-Roains-Kernel`
- Final ZIP: `Nethunter-Roains-Kernel.zip`, 31,129,437 bytes (29.69 MiB)
- ZIP SHA256: `4cc9a4a524258b64a605f8d528827556c85efc2272eb467b17ae95c7cdaa6d71`
- Kernel release: `5.15.223-g9860b31beb0b`
- Kernel `Image`: 40,880,640 bytes, SHA256
  `64ef42e4204110ab811d5171214fa0183b654590ec6b2d32e8073446f4e06cf2`
- Runtime modules in ZIP: 432; ZIP entries: 595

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
  `FIRMWARE_INVENTORY.md`, `WORKLOG.md`, `SHA256SUMS`.

## Remaining validation (NOT TESTED)

1. Actual device flash and boot with the new kernel.
2. Loading all prebuilt vendor/system modules on the new kernel.
3. Actual Magisk app install (Magisk is not installed on the device).
4. Actual KernelSU Next app install (no flash performed).
5. Actual OrangeFox recovery install.
6. Wi-Fi monitor mode/injection, external adapters, CAN, SDR, NFS and other
   hardware tests.
