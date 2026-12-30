# On-device Wi-Fi hardware test

Date: 2026-12-30
Device: Redmi Note 13 4G (`sapphire`), Android 16, AxionAOSP
Running kernel during test: stock `5.15.223-g9860b31beb0b` (no flash)
Adapter: Realtek `0bda:f179` RTL8188FU rev B (SMIC), product `802.11n`
Driver used: `mac80211.ko` and `rtl8xxxu.ko` from release ZIP built by CI run
`52755699179`, loaded manually inside the Stryker Debian chroot over SSH.

## External adapter result: PASS

The modules loaded on the stock kernel without error:

- `insmod mac80211.ko`: rc=0
- `insmod rtl8xxxu.ko`: rc=0
- `iw dev` showed `wlan1` on external `phy4`

Monitor mode:

- `ip link set wlan1 down`
- `iw dev wlan1 set type monitor`
- `ip link set wlan1 up`
- `iw dev wlan1 set freq 2412`
- `iw dev wlan1 info`: type monitor, channel 1 (2412 MHz), 20 MHz
- `tcpdump -i wlan1 -n -e` captured 802.11 frames (first run: 8 packets,
  60 packets received by filter, 0 dropped; later run: 3 packets captured,
  95 received).

Packet injection:

- `aireplay-ng --test --ignore-negative-one -a 30:C5:0F:64:9E:80 wlan1`
  on channel 11 reported `Injection is working!` and completed the directed
  probe test at 27/30 (90%).
- Scapy wildcard probe requests sent from spoofed MAC `02:11:22:33:44:55`
  got 15 probe responses addressed to that spoofed MAC.

The adapter is RTL8188FU rev B; users with the RTL8188FTV variant use the
same USB ID and driver. FTV hardware does not support 40 MHz; use 20 MHz.

## Notes and limits

- The first probe right after the initial plug-in failed once with
  `rtl8xxxu_init_device: Failed power on` (-16), then USB re-enumeration
  succeeded on the next probe. A power-on retry patch is now in the build
  script and compiled locally; its retry path was not triggered in a device
  test.
- Internal Qualcomm WCN3988 monitor mode uses the overlay
  `system/vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini` with
  `monitor_mode_concurrency=1`. It is packaged in the ZIP but not yet tested,
  because the device was not flashed or rebooted.
- Internal packet injection is not available from the signed Qualcomm
  driver/firmware. Only the external adapter supports injection.
- No flash was performed during this test.
