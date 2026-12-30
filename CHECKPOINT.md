# Session Checkpoint

Last updated: 2026-12-30

## Objective
Build **Nethunter-Roains-Kernel** for Redmi Note 13 4G (`sapphire`) with the pinned 5.15.223 kernel baseline.

## Kernel source baseline
- Repository: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire
- Branch: lineage-23.2
- Pinned commit: 9860b31beb0b5f4d31f4be0947aba256f3e63946
- Target release: 5.15.223-g9860b31beb0b

## Installer design on repair branch
- Branch: `fix/abi-and-anykernel-sapphire`; main branch untouched.
- One ZIP now has a dual installer design:
  - Recovery: AnyKernel3 update-binary and `anykernel.sh`.
  - Magisk app: Magisk module layout (`module.prop`, `customize.sh`); Magisk replaces update-binary with its module installer when installed from the app.
  - KernelSU Next app: KernelSU module layout (`module.prop`, `customize.sh`); uses `ksud boot-patch` to replace the kernel while preserving the existing ramdisk/root.
- Recovery path uses `BLOCK=boot; IS_SLOT_DEVICE=1; split_boot; flash_boot;`. The Redmi Note 13 4G split layout has the kernel in `boot` and generic ramdisk in `init_boot`; `dump_boot` aborts trying to unpack a nonexistent boot ramdisk. `write_boot` is not used because it invokes ramdisk repacking and optional generic partition flashing.
- Manager-mode installer checks device codename and active slot, makes a stock boot backup, checks target block and output size, and fails closed when its repacker is unavailable.
- Magisk manager path uses the installed Magisk arm64 `/data/adb/magisk/magiskboot`.
- KernelSU manager path uses `ksud boot-patch --boot <active boot block> --kernel <Image> --flash --kmi android13-5.15 --no-install`.
- Runtime modules are packaged under `system/lib/modules/<kernelrelease>` for manager module overlays. Recovery path currently flashes the kernel only; it does not install this module overlay.
- Pinned AnyKernel3 update-binary patch for SukiSU was removed because its expected fallback pattern does not exist in the pinned upstream core.
- Packaging checks verify the module metadata, `#MAGISK` marker, customize script syntax, AnyKernel3 payload, and kernel-release module tree.
- The dual-mode ZIP has NOT yet passed a fresh GitHub Actions build or device-side tests. Do not call it verified/flashable until then.

## Known old CI result
- Run: 52682843279 (success)
- Artifact: Nethunter-Roains-Kernel (27.66 MiB inner ZIP)
- 439 runtime modules packaged.
- Internal module ABI checks passed; vendor ABI remains unverified.
- This artifact predates all installer repairs. Its actual `anykernel.sh` called `dump_boot; write_boot;`, explaining the recovery abort on this split-boot device.

## Repair commits
- `eb8817f`: corrected AnyKernel3 recovery path to `split_boot; flash_boot;`.
- `318646c`: removed invalid SukiSU patch hook and updated packaging checks.
- `48e38a4`: removed invalid SukiSU patch test from workflow.
- `2471014`: added Magisk / KernelSU module metadata.
- `2d0faeb`: added manager-mode kernel installer.
- `56b3e75`: package dual-mode installer and runtime module overlay.
- `872f932`: validate module metadata and recovery marker.
- `248d886`: make manager installer fail closed and preserve boot backup.
- A new Actions run has not yet been observed for these changes.

## Remaining validation
1. Run a fresh Actions build and inspect the complete logs and ZIP.
2. Test Magisk app install, KernelSU Next app install, and OrangeFox install independently.
3. Confirm stock boot backup and rollback procedure on-device.
4. Obtain exact target-ROM vendor .ko files for vendor ABI CRC comparison.
5. Validate wireless injection drivers and firmware on-device.
6. Device-test boot, recovery, charging, Wi-Fi and module loading before stable release.
