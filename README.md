# Nethunter-Roains-Kernel — Redmi Note 13 4G (sapphire)

Experimental Kali NetHunter-oriented kernel build for the Redmi Note 13 4G
(`sapphire`) running the AxionAOSP / LineageOS 23.2-based target.

## Build

The GitHub Actions workflow is named **Build Nethunter-Roains-Kernel (sapphire)**.
It builds the pinned kernel source, applies the maintained 5.15 NetHunter patch,
builds the kernel and in-tree modules, checks module vermagic and imported-symbol
CRCs against the generated `Module.symvers`, and packages
`Nethunter-Roains-Kernel.zip`.

Run it from Actions → Build Nethunter-Roains-Kernel (sapphire) → Run workflow,
or push to the `fix/abi-and-anykernel-sapphire` repair branch.

The artifact is named **Nethunter-Roains-Kernel** and contains the flashable ZIP,
kernel Image, Module.symvers, build log and ABI report.

## Source baseline

- Repository: `The-Angel-Place-Sapphire/kernel_xiaomi_sapphire`
- Branch: `lineage-23.2`
- Pinned commit: `9860b31beb0b5f4d31f4be0947aba256f3e63946`
- Target kernel release: `5.15.223-g9860b31beb0b`

## Installer and module safety

The AnyKernel3 installer checks for the `sapphire` device before writing the
boot partition. AnyKernel3 is pinned to commit
`41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`. Built modules are staged through a
systemless helper module under `/system/lib/modules`. The installer supports
Magisk and KernelSU's existing detection path, plus a SukiSU/ksud-compatible
path that detects `/data/adb/ksud` or `/data/adb/ksu/bin/ksud` and stages the
helper in `/data/adb/modules_update/ak3-helper` for activation on reboot.
This is a filesystem/installer integration, not proof that SukiSU is installed
or that the ROM's module loader discovers this overlay. The installer does not
write to the read-only `/system_dlkm` or `/vendor_dlkm` partitions or replace
vendor modules. The external RTL8XXXU module is included for manual testing but
is not auto-loaded because the ROM's Qualcomm WLAN driver is already active.
Module deployment is not the same as successful module loading: each module
still requires on-device `insmod`/`modprobe` and hardware validation.

## ABI verification scope

The CI audit requires a non-empty `Module.symvers`, confirms
`CONFIG_MODULES=y` and `CONFIG_MODVERSIONS=y`, checks built-module vermagic,
and compares each built module's imported symbol CRCs with this build's
`Module.symvers`.

**This does not certify compatibility with prebuilt vendor modules.** That
requires the exact vendor `.ko` files from the same target ROM build and a
symbol-CRC comparison against the custom kernel's exports. The CI report states
this limitation explicitly when those reference modules are not supplied.

## NetHunter scope

The configuration enables selected wireless, USB HID/gadget, networking,
filesystem and container-related options. Actual external Wi-Fi monitor mode
and injection still require a supported adapter, driver, firmware and hardware
testing. Enabling kernel options alone does not guarantee injection support.

## Flashing warning

Experimental build. Do not flash until the GitHub Actions build and audit pass.
Keep a known-good boot image and recovery available. A successful CI build is
not a substitute for device boot, recovery, Wi-Fi, charging, and module-load
testing.
