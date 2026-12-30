# Firmware inventory

- Standalone firmware blobs inside ZIP: none
- RTL8188FU firmware: compiled into `system/lib/modules/5.15.223-g9860b31beb0b/extra/rtl8xxxu.ko` from pinned driver source `rtl8188fufw_fw.h` (runtime strings matching rtl8188f: 73).
- Wi-Fi regulatory database: `regulatory.db` and `regulatory.db.p7s` are expected from the target AxionAOSP ROM at /vendor/firmware (not replaced by this ZIP).
- Qualcomm WLAN firmware: stays in ROM vendor partitions and is not modified.
- No firmware files are written to /vendor/firmware, /vendor_dlkm, /system_dlkm or other partitions by this ZIP.
