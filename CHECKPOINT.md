# Session Checkpoint

Last updated: 2026-12-27

## Objective
Build a custom NetHunter kernel for Redmi Note 13 4G (sapphire) with AxionAOSP.

## Kernel source
- Repo: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire
- Branch: lineage-23.2-7.3
- Defconfig: arch/arm64/configs/vendor/sapphire_defconfig

## Workflow
- .github/workflows/build.yml + scripts/* (clone-source, setup-toolchain, build, pack-zip)
- Toolchain: neutron-clang-06092026
- Latest run: 52078372912 (success, 20m44s), artifact nethunter-sapphire
- Cancelled run: 52076891087 (used wrong repo)

## Device
- Kernel: Linux 5.15.223-g9860b31beb0b (Android clang 20.0.0 r547379)
- ROM: AxionAOSP / LineageOS 23.2
- KSU 3.4.2 running; KSU_MODULE=sshserverpwd
- SSH: dropbear on port 22, password auth enabled

## Blocked
- SSH root password unknown (tried "kali" and "kalis" - both failed)

## Next steps
1. Get correct SSH username/password from user.
2. Inspect device (KSU module config, kernel config) to align workflow.
3. Update build.sh NetHunter config list if needed.
