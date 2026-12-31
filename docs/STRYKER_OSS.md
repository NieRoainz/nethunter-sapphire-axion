# StrykerOSS RTL8188FU Integration Notes

## Current status

- Adapter: Realtek RTL8188FU / RTL8188FTV, USB ID 0bda:f179
- Kernel: Nethunter-Roains-Kernel 5.15.223 (sapphire)
- Driver: pinned rtl8xxxu.ko with embedded firmware (built from android-gki-wifi-injection e17efc7e)

## What the kernel provides

1. rtl8xxxu.ko in /system/lib/modules/<krel>/extra/ (Magisk/KernelSU overlay)
2. mac80211.ko + cfg80211.ko dependencies
3. modules.alias mapping 0bda:f179 -> rtl8xxxu
4. modprobe config at /system/etc/modprobe.d/rtl8xxxu.conf
5. Firmware embedded in rtl8xxxu.ko (no separate firmware file needed)

## StrykerOSS "No driver in Android" error

StrykerOSS checks whether the driver is loaded in the Android host kernel. Before this integration, the driver was only available as a manual insmod from /sdcard, so StrykerOSS could not find it.

With the Magisk/KernelSU module installed, the driver now auto-binds when the adapter is plugged in (via USB hotplug + modules.alias). After plugging in the adapter and waiting a few seconds, StrykerOSS should detect the driver.

## Remaining application-side limitations

StrykerOSS uses a curated driver database. If the app does not have an entry for RTL8188FU (0bda:f179), it may still report "No driver in Android" even though the kernel driver is loaded. This is an application-side limitation that cannot be fixed by kernel changes alone. The app maintainers would need to add RTL8188FU to their driver database.

## Where StrykerOSS looks

StrykerOSS runs a chroot at `/data/local/stryker/release`. Inside that
chroot it expects the usual Linux paths:

- Drivers: `/lib/modules/<kernel-release>/extra/` (rtl8xxxu.ko, mac80211.ko)
- Firmware: `/lib/firmware/rtlwifi/` (rtl8xxxu firmware, embedded in the
  module but still copied for compatibility)

The Android host kernel must also have the module available at
`/system/lib/modules/<kernel-release>/extra/` (Magisk/KernelSU overlay) and
the modprobe alias in `/system/etc/modprobe.d/rtl8xxxu.conf` so the driver
auto-binds when the adapter is plugged in.

`scripts/setup-stryker.sh` now copies drivers and firmware to both
`/sdcard/Stryker` and the chroot's standard paths above.

## Verification

After installing the kernel ZIP and plugging in the adapter:

    lsusb | grep -i 0bda
    dmesg | grep -iE 'rtl|8188|firmware|usb'
    lsmod | grep rtl8xxxu
    iw dev

If rtl8xxxu appears in lsmod and iw dev shows wlan1 (or similar), the driver is loaded and StrykerOSS should detect it.
EOF
echo "created"