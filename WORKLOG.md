# Worklog

## 2026-12-30

### Inspection
- Checked out `fix/abi-and-anykernel-sapphire` at `40455e6`.
- Inspected workflow, scripts, configs, device captures, git history and
  previous workflow runs. Run 54 succeeded and produced the pre-repair
  artifact (439 modules, 27.65 MiB ZIP).
- Connected to the device over SSH (port 2222). Confirmed KernelSU Next
  3.4.2, no Magisk, Android 16, slot `_a`, boot header v4, split boot.
- Pulled and inspected the device `sapphire-vendor-abi-audit.txt` and
  `ABI-compatibility-CRC.zip` (338 vendor_dlkm modules) for ABI reference.

### ABI root-cause analysis
- Compared device `cfg80211.ko` imported CRCs with run 54 `Module.symvers`:
  found 87 mismatches of 197, including `module_layout`.
- Reproduced an exact device baseline locally with clang-19 genksyms:
  device config + BTF enabled matched device CRCs for all tested symbols.
- Bisected config groups: `CONFIG_MAC80211_MESH` caused the net/device CRC
  changes; BTF/BTF_MODULES caused `module_layout`; container/nftables/devtmpfs
  options were ABI-unsafe.
- Built a reduced ABI-safe `config/nethunter.config` and verified 106 of 106
  tested vendor-imported CRCs match the device (including `module_layout`,
  `init_uts_ns`, `init_net`, `__alloc_skb`, `device_add`, `bpf_trace_run1`).

### Repairs applied
- Rewrote `config/nethunter.config` with ABI-safe options and BTF rules.
- Committed the vendor CRC reference map `device/vendor-abi-crcs.txt`
  (3629 symbols from 338 captured vendor modules) and the captured
  `device/cfg80211.ko` reference module.
- Updated `scripts/build.sh`: BTF invariants, forbidden ABI-changing
  options, wireless/CAN/SDR assertions.
- Updated `scripts/verify-abi.sh`: duplicate module check, BTF guard,
  full 3629-symbol vendor ABI map check, optional reference `.ko` check.
- Updated `config/customize.sh`: ARM64 Image magic validation, explicit
  device/slot checks, stock backup, verified KernelSU Next `ksud` flags,
  Magisk `magiskboot` path, size check, rollback output, test hooks.
- Updated `config/anykernel.sh`: pre-flash stock boot backup, cleanup on
  abort, split_boot/flash_boot only.
- Updated `scripts/pack-zip.sh`: preserved AK3 recovery marker plus
  `#MAGISK`, removed template files, added `ROLLBACK.txt`,
  `FIRMWARE-INFO.txt`, Image magic check, duplicate-module check,
  `SHA256SUMS`, stricter ZIP validation.
- Added `scripts/test-installers.sh` and
  `scripts/validate-package.sh`; wired both into the workflow, added
  `dwarves`/pahole dependency.
- Removed obsolete SukiSU patch/test scripts.

### Validation run on real device (read-only, no flash)
- KernelSU Next dry run on `/dev/block/by-name/boot_a` with
  `ksud boot-patch --kernel ... --kmi android13-5.15 --no-install --out`:
  PASS. Output 134,217,728 bytes fits boot partition.
- Magisk `magiskboot` dry run on the same boot image: PASS. Unpack detected
  header v4, kernel 42,973,696 bytes, ramdisk 0; repack with 37,493,248-byte
  Image succeeded, output fits partition. Temporary device files removed.

### Pending in this worklog
- Final CI build with the repaired config and vendor ABI gate.
- Final ZIP validation, documentation numbers and checksums.
