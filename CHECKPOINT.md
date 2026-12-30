# Session Checkpoint

Last updated: 2026-12-30

## Objective
Build **Nethunter-Roains-Kernel** for Redmi Note 13 4G (`sapphire`) with the pinned 5.15.223 kernel baseline.

## Kernel source baseline
- Repository: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire
- Branch: lineage-23.2
- Pinned commit: 9860b31beb0b5f4d31f4be0947aba256f3e63946
- Target release: 5.15.223-g9860b31beb0b

## Repair branch
- Branch: `fix/abi-and-anykernel-sapphire`
- Main branch has not been modified.
- Device uses split boot layout: kernel in `boot`, generic ramdisk in `init_boot`.
- Recovery installer must call `split_boot; flash_boot;`. AnyKernel3's `dump_boot` attempts ramdisk extraction and aborts when boot has no ramdisk. `write_boot` also invokes ramdisk repacking and generic partition flashing; it is not the right boot-only operation here.
- `BLOCK=boot` and `IS_SLOT_DEVICE=1` retain active-slot handling through AnyKernel3 partition resolution.
- Current AnyKernel3 package is recovery-only. It is NOT yet a native Magisk Manager / KernelSU Manager module ZIP: it lacks the Magisk module installer layout (`module.prop`, `customize.sh`, `#MAGISK` updater-script), and KernelSU manager expects a module ZIP rather than AnyKernel3's recovery backend.
- Removed the invalid SukiSU patch hook from packaging. Its expected fallback text does not exist in the pinned AnyKernel3 core; do not claim ksud support from that patch.
- Current packaging checks assert the split-boot boot-only flash path and ZIP payload structure.
- Build requires CONFIG_MODULES=y, CONFIG_MODVERSIONS=y and a non-empty Module.symvers.
- CI checks built-module vermagic and imported symbol CRCs against this build's Module.symvers.
- Vendor ABI is NOT certified until exact target-ROM vendor .ko reference modules are supplied and compared.

## Known old CI result
- Run: 52682843279 (success)
- Artifact: Nethunter-Roains-Kernel (27.66 MiB inner flash ZIP; outer downloaded artifact is larger)
- 439 runtime modules packaged.
- Internal module ABI checks passed.
- Vendor ABI remains unverified.
- The artifact predates the split-boot repair and its actual `anykernel.sh` calls `dump_boot; write_boot;`, explaining the recovery abort on a boot partition with no ramdisk.

## Changes on repair branch
- `f07f96b`: initial split-boot proposal (superseded; used the wrong `write_boot` call).
- `c8cb4ec`: packaging regression checks (superseded).
- `eb8817f`: corrected recovery installer to `BLOCK=boot; split_boot; flash_boot;`.
- `318646c`: removed the invalid SukiSU update-binary patch hook and updated packaging checks.
- `48e38a4`: removed the invalid SukiSU patch test from the workflow.
- A new successful Actions run has not yet been observed.

## Required remaining installer work
1. Build a single multi-format ZIP with Magisk module installer support, KernelSU module ZIP support, and recovery installation support. The manager install path must flash the kernel image to the active boot partition, not merely stage a systemless module.
2. Use a validated arm64 boot-image repacker in Magisk / recovery mode and the supported ksud path in KernelSU mode; create and verify a boot backup before writing.
3. Test ZIP structure and shell syntax for all three entry paths in CI.
4. Run a new Actions build and inspect its full logs and generated ZIP.
5. Obtain exact target-ROM vendor .ko modules for vendor ABI CRC comparison.
6. Validate wireless injection drivers and firmware on-device.
7. Device-test boot, recovery, charging, Wi-Fi and module loading before stable release.
