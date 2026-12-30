# ABI validation

Target: Redmi Note 13 4G (`sapphire`), kernel `5.15.223-g9860b31beb0b`,
AxionAOSP Android 16.

## 1. Internal kernel ABI

- `CONFIG_MODULES=y` and `CONFIG_MODVERSIONS=y` are required and checked by
  CI.
- `CONFIG_DEBUG_INFO_BTF=y` and `CONFIG_DEBUG_INFO_BTF_MODULES=y` are
  required and checked by CI. Disabling BTF removes fields from
  `struct module` and changes the `module_layout` CRC.
- Every built `.ko` is checked for:
  - vermagic matching `5.15.223-g9860b31beb0b`;
  - every imported symbol CRC matching this build's `Module.symvers`;
  - no duplicate module basenames.
- Initial run 54 checked 439 built modules / 17,314 imported CRC entries
  against its own `Module.symvers` and passed. That check alone could not
  detect vendor ABI breakage.

## 2. Vendor module ABI

Reference data captured from the target device:
- `sapphire-vendor-abi-audit.txt` and `ABI-compatibility-CRC.zip` pulled over
  SSH (read-only).
- 340 prebuilt modules: 338 `vendor_dlkm` modules + 2 `system_dlkm` modules
  (`zram.ko`, `zsmalloc.ko`).
- 3,699 unique imported symbols, with 0 CRC conflicts between modules.
- Of these, 2,622 symbols are exported by the device kernel itself (built-in
  vmlinux `__ksymtab_*` entries from `/proc/kallsyms`). They are listed in
  `device/vendor-kernel-abi-symbols.txt`.
- The other 1,077 imports are supplied by other prebuilt modules on the
  device. The build does not need to export those 1,077 symbols. 618 of them
  are also exported by this build and are CRC-checked too; 459 are not
  exported by this build and are supplied by the other prebuilt modules.
- Stored in repository as `device/vendor-abi-crcs.txt`.
- `device/cfg80211.ko` is also stored as a captured reference module
  (197 imported symbols, vermagic
  `5.15.223-g9860b31beb0b SMP preempt mod_unload modversions aarch64`).

### Initial failure found (run 54 kernel vs device cfg80211.ko)

- 110 / 197 imported CRCs matched; 87 mismatched.
- `module_layout`: device `0x0222dd63`, run 54 kernel `0xf77d6cc4`.
- Cause 1: BTF/BTF_MODULES were disabled.
- Cause 2: `CONFIG_MAC80211_MESH=y` changed `struct net_device` layout and
  broke net/device CRCs.
- Cause 3: container/nftables/devtmpfs/squashfs options changed exported
  type layouts.

### Repair and local verification

- Baseline test with exact device config + BTF enabled reproduced device
  CRCs: `module_layout=0x0222dd63`, `init_uts_ns=0xcccbdadf`,
  `param_ops_int=0x65cafe5c`, `of_find_property=0xba82ac8f`.
- Reduced ABI-safe config verified locally with genksyms on 600+ files:
  - 106 / 106 cfg80211-imported symbols checked matched;
  - 3,032 / 3,629 vendor_dlkm symbols checked matched with 0 mismatch;
  - all 127 `zram.ko` and 56 `zsmalloc.ko` imports were checked locally where
    compiled and matched (0 mismatch).
- CI runs `scripts/verify-abi.sh`, which checks all 2,622 kernel-exported
  symbols in `device/vendor-kernel-abi-symbols.txt` against the built
  `Module.symvers` and fails on any missing symbol or CRC mismatch. It also
  CRC-checks module-provided imports that the build exports.

### CI failure found and corrected during validation

Run `52738597580` built the kernel successfully and reported 0 CRC
mismatches, but failed with 459 symbols "absent from Module.symvers". All 459
are exported by other prebuilt vendor modules on the device (for example
`wcd_free_irq` from `wcd_core_dlkm`, `gsi_alloc_channel` from `gsim`, and
`wlfw_*` from `wlan_firmware_service`). They are not kernel exports. The
reference list was corrected to separate built-in kernel exports (2,622)
from module-provided imports (1,077).

### Final CI result

- Run `52755699179` (success, 2026-12-30), commit `446ade3`.
- Built modules: 432; `Module.symvers`: 17,690 exported symbols;
  built-module imported CRC entries checked: 16,559, all match.
- Kernel-exported symbols required: 2,622; matched: 2,622; missing: 0;
  CRC mismatches: 0.
- Module-provided imports skipped (supplied by other prebuilt modules): 459.
- Module-provided imports also exported by this build and matched: 618.
- Reference `cfg80211.ko`: 197/197 imported symbol CRCs match.
- Downloaded `Module.symvers` was re-checked locally against the reference
  maps: same result (0 missing, 0 mismatch).
- Full CI report: `out/abi-report.md` in artifact run `52755699179`.
- Note: CI run `52738597580` failed only because the first reference map
  expected module-provided symbols from the kernel. That was fixed before
  run `52743338362`; no CRC mismatches were ever reported.

## 3. Actual device module-loading validation

- Not tested with the new kernel. The device was not flashed automatically.
- The existing stock kernel is currently running with all 338 vendor_dlkm
  modules and both system_dlkm modules.
- After flashing, verify with `dmesg`, `lsmod`, Wi-Fi, charging, camera,
  audio, touch and sensor tests.

## 4. Rejected/forbidden options

The build fails if any of these become enabled:
`CONFIG_MAC80211_MESH`, `CONFIG_CFG80211_WEXT`, `CONFIG_NF_TABLES`,
`CONFIG_DEVTMPFS`, `CONFIG_USER_NS`, `CONFIG_PID_NS`, `CONFIG_IPC_NS`,
`CONFIG_CHECKPOINT_RESTORE`, `CONFIG_SQUASHFS`.

Consequence: Docker user-namespace and nftables support are not enabled in
this release because they would break vendor module compatibility.
