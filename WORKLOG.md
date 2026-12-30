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

## Final validation

- Run `52738597580` built the kernel (432 modules, 0 CRC mismatches) but the
  new vendor ABI gate failed with 459 "missing" symbols. Analysis showed all
  459 are exported by other prebuilt vendor modules, not by the kernel.
- Pulled device `/proc/kallsyms` (read-only) and separated built-in kernel
  exports (2,622 imported symbols) from module-provided imports (1,077).
  Added `device/vendor-kernel-abi-symbols.txt`; updated `verify-abi.sh`.
- Final run `52743338362` succeeded: build, installer validation, 2,622/2,622
  kernel ABI match, package validation, upload.
- Downloaded the artifact (ZIP 31,129,437 bytes, 432 modules, 595 entries),
  verified `SHA256SUMS`, re-checked vendor ABI from `Module.symvers`
  (0 missing, 0 mismatch) and re-ran package validation locally.
- Fixed report-format bugs in `scripts/validate-package.sh` (markdown
  escaping, CAN built-in vs module list, firmware blob filter); the ZIP and
  kernel hashes are unchanged.
- Re-ran both real-device read-only repack dry runs with the final
  40,880,640-byte Image: KernelSU Next `ksud` PASS, Magisk `magiskboot`
  PASS. Temporary device files removed.
- Wrote final reports, `SHA256SUMS` and copied the final ZIP into the repo.
- Device flashing, actual manager/recovery install, boot and hardware tests
  remain NOT TESTED.

## Wi-Fi monitor mode and injection update

- Inspected device `qca_cld3_wlan.ko` and its source in
  `kernel_xiaomi_sapphire-modules`.
- Tested `iw phy#0 interface add mon0 type monitor` on the live device:
  driver returned `Adding monitor interface not supported` (no state change;
  `wlan0` stayed connected).
- Source shows monitor interface creation requires
  `monitor_mode_concurrency=1` in `WCNSS_qcom_cfg.ini` (default is
  no-support). Added `config/WCNSS_qcom_cfg.ini` with that line before the
  `END` marker, packaged it at
  `system/vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini`, and added
  `WIFI-MONITOR.txt`.
- Final CI run `52755699179` succeeded: 432 modules, ABI 2,622/2,622 matched,
  package validation PASS including the internal monitor overlay.
- New ZIP: 31,137,044 bytes, 601 entries, SHA256
  `34bb7b84495dc99fa2a62d4876dd567c006068de97217a2270411aedbcaf945c`.
- Re-ran KernelSU Next `ksud` and Magisk `magiskboot` read-only repack dry
  runs with the new Image: PASS; device files cleaned.
- Internal monitor behavior with the overlay still needs a reboot/on-device
  test. Internal packet injection is not available through the Qualcomm
  driver. External adapter hardware testing remains pending.

## External adapter on-device test and power-on retry

- Loaded release `mac80211.ko` + `rtl8xxxu.ko` from run `52755699179` on the
  stock kernel (no flash). Realtek `0bda:f179` RTL8188FU rev B detected;
  `wlan1` created.
- Monitor mode PASS: `wlan1` switched to monitor, channel 1 (2412 MHz);
  tcpdump captured 802.11 frames.
- Injection PASS: `aireplay-ng --test --ignore-negative-one` on channel 11
  reported `Injection is working!` (27/30 = 90%); Scapy wildcard probe
  requests from a spoofed MAC got 15 probe responses.
- First probe at initial plug-in failed once with `Failed power on` (-16);
  USB re-enumeration then succeeded. Added `patches/rtl8xxxu-power-on-retry.patch`
  (8 attempts, 200 ms sleep between retries), applied by
  `scripts/build-rtl8xxxu.sh`; patch applies cleanly to pinned commit and
  compiled locally with matching vermagic.
- Updated `config/WIFI-MONITOR.txt`, root `WIFI-MONITOR.txt`, README and
  added `HARDWARE_TEST.md`.
- Internal monitor overlay remains untested until manager install + reboot.
  Internal injection is not supported by the Qualcomm driver/firmware.
