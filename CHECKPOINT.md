# Session Checkpoint

Last updated: 2026-12-30

## Objective
Build **Nethunter-Roains-Kernel** for Redmi Note 13 4G (`sapphire`) on AxionAOSP / LineageOS 23.2-based target.

## Kernel source baseline
- Repository: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire
- Branch: lineage-23.2
- Pinned commit: 9860b31beb0b5f4d31f4be0947aba256f3e63946
- Target release: 5.15.223-g9860b31beb0b

## Repair branch
- Branch: `fix/abi-and-anykernel-sapphire`
- Main branch has not been modified.
- AnyKernel device check enabled for `sapphire`.
- Automatic module installation deliberately disabled pending confirmation of the ROM's DLKM partition layout and signing policy.
- Module install tree is preserved in the ZIP without flattening paths.
- Build requires CONFIG_MODULES=y, CONFIG_MODVERSIONS=y and a non-empty Module.symvers.
- CI checks built-module vermagic and imported symbol CRCs against the current build's Module.symvers.
- CI explicitly reports vendor ABI as unverified unless exact target-ROM vendor modules are provided.

## GitHub Actions
- Workflow: Build Nethunter-Roains-Kernel (sapphire)
- Artifact: Nethunter-Roains-Kernel
- Artifact includes flashable ZIP, Image, Module.symvers, build log and ABI report.
- Repair-branch workflow run is in progress; inspect Actions before treating the output as validated.

## Outstanding work
1. Inspect CI result and correct any build or audit failures.
2. Obtain exact target-ROM vendor .ko modules to perform vendor symbol CRC comparison.
3. Validate actual wireless injection drivers and firmware.
4. Confirm boot / init_boot / vendor_boot / DLKM partition handling against the installed ROM.
5. Device-test boot, recovery, charging, Wi-Fi, and module loading before any stable release.
