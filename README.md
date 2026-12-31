# Nethunter-Roains-Kernel — Redmi Note 13 4G (sapphire)

NetHunter-oriented kernel build for the Redmi Note 13 4G (`sapphire`) on
AxionAOSP (Android 16, split boot layout, KernelSU Next target).

## Build

The GitHub Actions workflow **Build Nethunter-Roains-Kernel (sapphire)** builds
the pinned kernel, checks vendor module ABI, validates the installer scripts,
packages `Nethunter-Roains-Kernel.zip` and writes `out/SHA256SUMS`.

Run it from Actions → Build Nethunter-Roains-Kernel (sapphire) → Run workflow,
or push to `fix/abi-and-anykernel-sapphire`.

## Source baseline

- Repository: `The-Angel-Place-Sapphire/kernel_xiaomi_sapphire`
- Branch: `lineage-23.2`
- Pinned commit: `9860b31beb0b5f4d31f4be0947aba256f3e63946`
- Kernel release: `5.15.223-g9860b31beb0b`

## Universal ZIP installer

One ZIP contains three independent installation paths:

1. **Magisk app** — module metadata (`module.prop`, `customize.sh`) triggers
   the Magisk module installer. `customize.sh` backs up the active boot
   partition, uses Magisk's `magiskboot` to replace only the kernel in `boot`,
   checks total size, and writes to the active slot's `boot` partition.
2. **KernelSU Next app** — the same `customize.sh` detects `ksud` and runs:
   `ksud boot-patch --boot <active boot> --kernel Image --flash --kmi android13-5.15 --no-install`.
   This keeps the existing LKM/root in `init_boot` and replaces only the kernel.
3. **OrangeFox / AnyKernel3 recovery** — `META-INF/.../update-binary` runs
   `anykernel.sh`, which backs up the active boot partition, then uses
   `split_boot; flash_boot;` for the split boot layout. `init_boot`, `vendor_boot`
   and `dtbo` are not written.

Backups and rollback instructions are in `ROLLBACK.txt` inside the ZIP.

## Vendor ABI safety

The target device has 340 captured prebuilt modules (338 `vendor_dlkm` +
2 `system_dlkm`) that import 3,699 unique symbols. `device/vendor-abi-crcs.txt`
stores their expected CRCs. `device/vendor-kernel-abi-symbols.txt` lists the
2,622 of those imports that the device kernel itself exports; CI fails if any
of them is missing or has a different CRC. Another 1,077 imports are supplied
by other prebuilt modules on the device: 459 are not exported by this build,
and 618 are also exported by this build and must match their CRC.

BTF (`CONFIG_DEBUG_INFO_BTF` and `CONFIG_DEBUG_INFO_BTF_MODULES`) must stay
enabled: disabling it changes `struct module` and the `module_layout` CRC.
Options such as `CONFIG_MAC80211_MESH`, `CONFIG_CFG80211_WEXT`, `CONFIG_NF_TABLES`,
`CONFIG_DEVTMPFS`, `CONFIG_USER_NS`, `CONFIG_PID_NS` and `CONFIG_SQUASHFS`
are intentionally not enabled because they change exported type layouts.

## NetHunter scope

The config adds external Wi-Fi support (`MAC80211` + pinned RTL8188FU
`rtl8xxxu.ko`), USB HID/gadget (already present on the device), CAN USB
drivers, SDR/RTL-SDR drivers, selected netfilter targets/matches and NFS.
The RTL8188FU firmware is embedded in `rtl8xxxu.ko`. Enabling options is not
proof of hardware function: monitor mode, packet injection, CAN, SDR and
external adapters still need device hardware testing.

## Wi-Fi monitor mode and injection

- **Internal Wi-Fi (Qualcomm WCN3988 / `qca_cld3_wlan`):** the vendor driver
  supports managed, AP and monitor interface modes. It requires
  `monitor_mode_concurrency=1` in
  `/vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini`. The manager ZIP now
  overlays a copy of that file with this option. Adding a monitor interface
  disconnects an active managed connection first. Internal packet injection
  is not supported by the signed Qualcomm driver and firmware.
- **External USB Wi-Fi (RTL8188FU / RTL8188FTV, USB ID `0bda:f179`):**
  `mac80211`, `cfg80211` and the pinned RTL8188FU driver with embedded
  firmware are in the ZIP, together with the NetHunter mac80211 injection
  patch and a power-on retry patch. On-device test with the release modules
  on the stock kernel: monitor mode capture PASS and packet injection PASS
  (`aireplay-ng --test` reported `Injection is working!`). FTV hardware uses
  20 MHz only. Other adapter chipsets need their driver added.
- Internal monitor mode with the overlay is not yet tested after manager
  install and reboot. Internal injection is not possible with the Qualcomm
  driver.
- See `WIFI-MONITOR.txt` inside the ZIP and `HARDWARE_TEST.md` for commands,
  evidence and limits.

## StrykerOSS integration

StrykerOSS detects the RTL8188FU adapter when `rtl8xxxu.ko` is present in the
host module tree (`/system/lib/modules/<kernel-release>/extra/`) with a
matching `modules.alias` entry (`usb:v0BDApF179d*…rtl8xxxu`). The Magisk /
KernelSU ZIP installs the module there, so ueventd auto-loads it on plug-in.
Manual `insmod` works but does not guarantee detection.

- `scripts/setup-stryker.sh` copies the module and firmware into the chroot
  (`/data/local/stryker/release/…`) for StrykerOSS use.
- `scripts/load-external-wifi.sh` loads the module, syncs firmware, and falls
  back to the chroot module directory.
- `docs/STRYKER_OSS.md` documents where StrykerOSS looks for drivers.
- A dedicated workflow `build-stryker.yml` builds the kernel and verifies the
  ZIP contains the StrykerOSS-required `modules.alias` entry and
  `rtl8xxxu.ko`.

## Flashing warning

Experimental build. Device flashing and recovery tests are still pending.
Keep a known-good boot image for both slots. A successful CI build does not
replace device boot, recovery, Wi-Fi, charging and module-load testing.
