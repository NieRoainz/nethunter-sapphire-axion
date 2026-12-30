# Installer validation

ZIP: `Nethunter-Roains-Kernel.zip`
Device: Redmi Note 13 4G (`sapphire`), split boot (kernel in `boot`,
generic ramdisk in `init_boot`), A/B slots, boot header v4.

Device manager facts from SSH inspection:
- KernelSU Next 3.4.2, package `com.rifsxd.ksunext`.
- `/data/adb/ksud` present; no Magisk installed.
- Active slot `_a`; boot partition 128 MiB; `init_boot` 8 MiB.
- `ksud boot-info current-kmi` fails on this kernel, so `--kmi
  android13-5.15` is passed explicitly. `android13-5.15` is in the manager's
  supported KMI list.

## ZIP entrypoint design

| Environment | Entrypoint executed | Kernel target |
|---|---|---|
| Magisk app | `module.prop` + `customize.sh` (Magisk module installer) | active `boot` slot via `magiskboot` |
| KernelSU Next app | `module.prop` + `customize.sh` (KernelSU module installer) | active `boot` slot via `ksud boot-patch` |
| OrangeFox recovery | `META-INF/com/google/android/update-binary` + `anykernel.sh` (AnyKernel3 pinned) | active `boot` slot via `split_boot; flash_boot;` |

Only one path runs in each environment. `init_boot`, `vendor_boot` and
`dtbo` are not written.

## 1. Magisk app path

- Metadata: `module.prop` has `id=nethunter_roains_kernel`,
  `name=Nethunter-Roains-Kernel`, `version=5.15.223-g9860b31beb0b`.
- `customize.sh` validates `$MODPATH/Image` ARM64 magic, device codename
  `sapphire`, active slot (from `ro.boot.slot_suffix` or cmdline), and
  active `boot<slot>` block.
- Creates one-time backup at
  `/data/adb/nethunter-roains-kernel/boot<slot>-stock.img`.
- Uses `/data/adb/magisk/magiskboot` to unpack, replace `kernel`, repack,
  check output size against partition size, then `dd` with `conv=fsync`.
- Prints rollback command.
- Shell syntax: PASS (`sh -n`).
- Script simulation with mocks (`scripts/test-installers.sh`): PASS
  (backup content equal to original, kernel write performed, wrong device
  aborted without write, invalid Image aborted without write).
- Real device dry run (read-only, no flash): PASS. Ran pinned AnyKernel3
  `magiskboot` on a copy of the real `boot_a`: header v4, original kernel
  42,973,696 bytes, ramdisk 0; repack with the final 40,880,640-byte Image
  succeeded (new kernel size 40,880,640 bytes) and output 134,217,728 bytes
  fits the 128 MiB partition.
- Actual Magisk app installation: **NOT TESTED** (Magisk is not installed on
  this device).

## 2. KernelSU Next app path

- `customize.sh` detects `ksud` (`/data/adb/ksud`, `/data/adb/ksu/bin/ksud`,
  `/data/adb/sukisu/bin/ksud`) or `KSU=true`.
- Backs up the active boot partition first.
- Runs verified KernelSU Next 3.4.2 command:
  `ksud boot-patch --boot <active boot> --kernel Image --flash --kmi android13-5.15 --no-install`.
- `--no-install` preserves the existing KernelSU Next LKM/root in `init_boot`
  and only replaces the kernel.
- Shell syntax: PASS.
- Script simulation with mocks: PASS; exact arguments verified.
- Real device dry run (read-only, no flash): PASS with the final
  40,880,640-byte `Image` using `ksud boot-patch --boot
  /dev/block/by-name/boot_a --kernel <Image> --kmi android13-5.15
  --no-install --out ...`; output 134,217,728 bytes fits the 128 MiB boot
  partition.
- Actual KernelSU Next app flash: **NOT TESTED** (not flashed automatically).

## 3. OrangeFox / AnyKernel3 recovery path

- AnyKernel3 pinned to `41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1`.
- `anykernel.sh`: `do.devicecheck=1` (`device.name1=sapphire`),
  `do.modules=0`, `BLOCK=boot`, `IS_SLOT_DEVICE=1`, `split_boot; flash_boot;`.
  Does not call `dump_boot` or `write_boot`.
- Backs up active boot partition to
  `/sdcard/Nethunter-Roains-Kernel-backup/boot<slot>-stock.img` (fallback
  `/tmp/Nethunter-Roains-Kernel-backup/`), aborts if backup fails.
- `updater-script` keeps `#FLASHAFTERUPDATEV2` and adds `#MAGISK`.
- `do.cleanup=1`, `do.cleanuponabort=1`.
- Shell syntax and structure: PASS in CI packaging validation.
- Actual OrangeFox recovery flash: **NOT TESTED** (requires recovery boot
  and a deliberate user flash).

## Final package check

- Final ZIP: `Nethunter-Roains-Kernel.zip`, 31,137,044 bytes (29.69 MiB),
  SHA256 `34bb7b84495dc99fa2a62d4876dd567c006068de97217a2270411aedbcaf945c`.
- 601 ZIP entries, 432 modules, no duplicate modules, all vermagic match.
- ZIP integrity, size limit, ARM64 Image magic, installer syntax,
  `#FLASHAFTERUPDATEV2` and `#MAGISK` markers, rollback file, firmware file:
  PASS.
- CI run: `52755699179` (success).

## Overall status

| Method | Script / dry run | Actual device install |
|---|---|---|
| Magisk app | PASS (simulation + real boot-image repack) | NOT TESTED |
| KernelSU Next app | PASS (simulation + real boot-image repack) | NOT TESTED |
| OrangeFox recovery | PASS (static + package validation) | NOT TESTED |

The package is **not** claimed as universally flash-verified until all
three paths pass on-device tests. Do not flash a physical device
automatically.
