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
- AnyKernel3 device check enabled for `sapphire`.
- Device uses split boot layout: kernel in `boot`, generic ramdisk in `init_boot`.
- Installer must call `split_boot` followed by `write_boot`; it must not call `dump_boot`, which requires a ramdisk in boot and aborts on this layout.
- `BLOCK=boot` and `IS_SLOT_DEVICE=1` retain active-slot handling.
- AnyKernel3 helper-module payload is staged systemlessly for supported Magisk / KernelSU and ksud-compatible SukiSU environments.
- `scripts/pack-zip.sh` now guards the split-boot installer contract and checks required ZIP payload files.
- Build requires CONFIG_MODULES=y, CONFIG_MODVERSIONS=y and a non-empty Module.symvers.
- CI checks built-module vermagic and imported symbol CRCs against this build's Module.symvers.
- Vendor ABI is NOT certified until exact target-ROM vendor .ko reference modules are supplied and compared.

## Known CI result
- Run: 52682843279 (success)
- Artifact: Nethunter-Roains-Kernel (27.66 MiB inner flash ZIP)
- 439 runtime modules packaged.
- Internal module ABI checks passed.
- Vendor ABI remains unverified.
- This run predates the split-boot installer repair and does not validate the repaired ZIP.

## Installer repair
- Updated `config/anykernel.sh` to use `split_boot; write_boot;`.
- Added packaging regression checks in `scripts/pack-zip.sh`.
- Repair commits: `f07f96b` and `c8cb4ec`.
- A new Actions run and device-side recovery / KernelSU Next / Magisk-rooted Kernel Flasher testing are still required before declaring the ZIP flashable.

## Outstanding work
1. Confirm a new CI build passes after the installer repair.
2. Obtain exact target-ROM vendor .ko modules for vendor ABI CRC comparison.
3. Validate wireless injection drivers and firmware on-device.
4. Confirm boot, init_boot, vendor_boot, dtbo and DLKM handling against the installed ROM.
5. Device-test boot, recovery, charging, Wi-Fi and module loading before stable release.
