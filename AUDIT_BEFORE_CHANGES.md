# Audit before changes

Date: 2026-12-30
Branch: `fix/abi-and-anykernel-sapphire`
Starting commit: `40455e6 Document universal installer design and validation limits`

## 1. Current project state

- Repository: `https://github.com/NieRoainz/nethunter-sapphire-axion`
- Working tree was clean on the repair branch. `main` was at `9f8432d`.
- Project files: `.github/workflows/build.yml`, `config/` (`anykernel.sh`,
  `customize.sh`, `module.prop`, `nethunter.config`), `device/` (captured
  device files), `scripts/` (clone, patches, toolchain, build, RTL8xxxu,
  ABI verify, pack, old SukiSU patch/test scripts).
- No kernel source or build artifacts were stored in the repository. CI clones
  the pinned source at build time.
- Last completed workflow: run 54 (`52712626082`, success) on commit `40455e6`.
  Artifact size 47,530,638 bytes; inner ZIP 28,996,303 bytes (27.65 MiB);
  439 runtime modules; `Image` 37,493,248 bytes.

## 2. Confirmed working configurations

- Kernel source: `The-Angel-Place-Sapphire/kernel_xiaomi_sapphire`
  branch `lineage-23.2`, pinned commit
  `9860b31beb0b5f4d31f4be0947aba256f3e63946`.
- Kernel release matches the device: `5.15.223-g9860b31beb0b`.
- Host deps, Neutron clang `06092026`, `.scmversion = -g9860b31beb0b`, and
  the vermagic string match the device.
- NetHunter wifi-injection patch applies cleanly.
- CI built `Image` + 439 modules, internal module ABI check passed, ZIP
  integrity and size checks passed.
- AnyKernel3 pinned to `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`.
- Device facts verified over SSH (read-only):
  - Device `sapphire`, Android 16, active slot `_a`, A/B true.
  - Manager is **KernelSU Next 3.4.2** (`com.rifsxd.ksunext`), root context
    `u:r:ksu:s0`; `/data/adb/ksud` exists. Magisk is not installed.
  - `ksud boot-info supported-kmis` includes `android13-5.15`.
  - `ksud boot-info current-kmi` fails on this kernel, so `--kmi` must be
    passed explicitly.
  - `ksud boot-patch --help` confirms `--boot`, `--kernel`, `--flash`,
    `--kmi`, `--no-install`.
  - Boot partition: header v4, kernel 42,973,696 bytes, ramdisk 0,
    partition 128 MiB. `init_boot`: header v4, ramdisk 3,809,491 bytes,
    partition 8 MiB. Split boot layout is confirmed.
  - `vendor_boot`, `dtbo`, `boot_a/b`, `init_boot_a/b` exist.

## 3. Broken configurations

### 3.1 Vendor ABI (critical)

- Checked the captured device `device/cfg80211.ko` against run 54's
  `Module.symvers`: 110 of 197 imported CRCs matched, **87 mismatched**.
- `module_layout` mismatched: device `0x0222dd63`, built kernel
  `0xf77d6cc4`. Every modversion-checked vendor module fails to load on
  such a kernel.
- Root causes found by local genksyms testing against the exact device config:
  1. `CONFIG_DEBUG_INFO_BTF=n` / `CONFIG_DEBUG_INFO_BTF_MODULES=n` removed
     fields from `struct module` and changed `module_layout`.
  2. `CONFIG_MAC80211_MESH=y` added fields to `struct net_device` and
     changed net/device CRCs.
  3. Container/nftables/devtmpfs/squashfs options (`CONFIG_NF_TABLES`,
     `CONFIG_USER_NS`, `CONFIG_PID_NS`, `CONFIG_IPC_NS`, `CONFIG_CGROUP_*`
     changes, `CONFIG_DEVTMPFS`, `CONFIG_SQUASHFS`, `CONFIG_CFG80211_WEXT`)
     change exported type layouts.
- With the exact device config plus BTF enabled, test CRCs matched the
  device (`module_layout 0x0222dd63`, `init_uts_ns 0xcccbdadf`,
  `param_ops_int 0x65cafe5c`, `of_find_property 0xba82ac8f`).
- A full vendor reference was captured from the target ROM:
  338 `vendor_dlkm` modules contain 3629 unique imported symbols with
  0 CRC conflicts between modules.

### 3.2 Config and build issues

- `nethunter.config` used wrong/nonexistent symbols
  (`CONFIG_USB_CONFIGFS_F_MASS_STORAGE`, `_F_ACM`, `_F_SERIAL`,
  `_F_RNDIS`, plus duplicate entries) that olddefconfig silently dropped.
- `nethunter.config` forced `CONFIG_CAN_RAW=m`, `CONFIG_CAN_BCM=m`,
  `CONFIG_CAN_DEV=m` where the device has them built-in, and changed other
  device values unnecessarily.
- `scripts/build.sh` had no BTF or forbidden-option ABI guard.
- `scripts/verify-abi.sh` checked only built modules against their own
  `Module.symvers`; it could not detect vendor ABI breakage and reported
  vendor ABI as "not supplied".

### 3.3 Installer and packaging issues

- `config/customize.sh`:
  - no kernel image format validation;
  - no explicit rollback instructions;
  - hard-coded paths were not testable;
  - Manager path only verified by inspection, not simulated.
- `config/anykernel.sh`:
  - no stock boot backup in the recovery path;
  - `do.cleanuponabort=0`.
- `scripts/pack-zip.sh`:
  - copied obsolete AnyKernel3 template files (`.github/`, `README.md`,
    placeholder dirs);
  - overwrote the AnyKernel3 `#FLASHAFTERUPDATEV2` marker in
    `updater-script`;
  - no kernel Image magic check, no duplicate-module check, no
    `ROLLBACK.txt`, no `SHA256SUMS`, no firmware note.
- Workflow had no installer test step, no `dwarves` package for BTF, no
  package-validation step, no checksum/vendor ABI reports in the artifact.

## 4. Unverified components

- Actual flashing/booting of any candidate kernel on the device.
- Magisk app installation path (Magisk is not installed on the device).
- OrangeFox recovery installation path (not run in recovery).
- Hardware behavior of monitor mode, packet injection, external adapters
  (RTL8188FU/RTL8812AU), CAN, SDR, Bluetooth USB, HID/gadget, NFS.
- Other ROM/vendor modules beyond the captured `vendor_dlkm` set (for
  example modules under `/vendor/lib/modules` or `/system_dlkm`).

## 5. Duplicate or obsolete files

- `scripts/patch-anykernel-sukisu.sh` and
  `scripts/test-anykernel-sukisu.sh` are obsolete: they patch a fallback
  branch that does not exist in the pinned AnyKernel3 and are not called
  by the workflow.
- Wrong/duplicate config entries listed above.
- AnyKernel3 template files and placeholder directories listed above.

## 6. Required repairs

1. Replace `nethunter.config` with an ABI-safe option set; keep BTF and
   BTF_MODULES enabled; remove ABI-breaking options.
2. Install `dwarves` (pahole) in CI; add BTF and forbidden-option guards.
3. Add the full vendor ABI reference map (`device/vendor-abi-crcs.txt`)
   and enforce it in `verify-abi.sh`.
4. Repair `customize.sh`, `anykernel.sh`, `pack-zip.sh`; add rollback
   instructions, backup, image validation, cleanup, and installer tests.
5. Add package validation, inventory reports, and SHA256 generation.
6. Remove obsolete SukiSU scripts.
7. Build and validate in CI, then verify the final ZIP on the device
   without flashing it automatically.

## 7. Compatibility risks

- Vendor modules in `/vendor/lib/modules`, `/vendor_dlkm` and
  `/system_dlkm` all check `module_layout` and imported CRCs. Any config
  that changes exported type layout breaks boot, Wi-Fi, charging, camera,
  audio or touch.
- The KernelSU Next Manager path replaces only the kernel in `boot` and
  preserves the existing LKM/root in `init_boot`; a stock, unrooted device
  would need KernelSU Next to patch root separately.
- `ksud boot-patch` auto-KMI detection fails on this kernel version string;
  the installer must pass `--kmi android13-5.15`.
- Enabling new drivers does not prove hardware works; injection, SDR and
  CAN need device testing with supported adapters.
