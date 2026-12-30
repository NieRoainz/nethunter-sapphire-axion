# Session Checkpoint

Last updated: 2026-12-29

## Objective
Build a Kali NetHunter kernel for Redmi Note 13 4G (sapphire) with AxionAOSP, matching the device kernel ABI/CRC, with NetHunter and Docker support, the 5.15 wifi injection patch, and the display name "Nethunter-Roains-Kernel".

## Kernel source
- Repo: The-Angel-Place-Sapphire/kernel_xiaomi_sapphire
- Branch: lineage-23.2
- Pinned commit: 9860b31beb0b5f4d31f4be0947aba256f3e63946
- Device kernel: Linux 5.15.223-g9860b31beb0b

## Workflow
- .github/workflows/build.yml + scripts/* (clone-source, apply-nethunter-patches, setup-toolchain, build, pack-zip)
- Toolchain: neutron-clang-06092026
- NetHunter patches: https://github.com/NieRoainz/kali-nethunter-kernel-patches
- Latest run: 52618472703 (success)
- Artifact: Nethunter-Roains-Kernel (contains Nethunter-Roains-Kernel.zip and out/dist/Image)

## Device
- ROM: AxionAOSP / LineageOS 23.2
- SSH: sshpass -p kali ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 2222 root@localhost

## Status
- vermagic matches device: 5.15.223-g9860b31beb0b SMP preempt mod_unload modversions aarch64
- BTF disabled (pahole unavailable in CI)
- .scmversion keeps vermagic clean
- AnyKernel3 configured for sapphire (boot, slot device, no device check)
- Config seeded from device/config.gz plus NetHunter and Docker options

## Next steps
- Test the flashable zip on the device.
- Verify wifi injection and Docker functionality.
