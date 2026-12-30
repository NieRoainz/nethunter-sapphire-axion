# NetHunter Kernel Builder — Redmi Note 13 4G (sapphire) with AxionAOSP

GitHub Actions workflow to build a custom **msm-5.15** kernel for **Redmi Note 13 4G (sapphire)** with Kali NetHunter-relevant options enabled.

## How to build

1. Go to the **Actions** tab → **Build Nethunter-Roains-Kernel (sapphire)** → **Run workflow**.
2. Wait for the build to finish (~20 min).
3. Download the **Nethunter-Roains-Kernel** artifact containing `Nethunter-Roains-Kernel.zip` and `out/dist/Image`.

## Base kernel source

- `The-Angel-Place-Sapphire/kernel_xiaomi_sapphire` @ commit `9860b31beb0b5f4d31f4be0947aba256f3e63946` on `lineage-23.2` (msm-5.15, matches the device kernel `5.15.223-g9860b31beb0b`).

## NetHunter / Docker support

- Applies the 5.15 wifi injection patch from `NieRoainz/kali-nethunter-kernel-patches`.
- Enables NetHunter-relevant options (wireless/monitor mode, USB HID/gadget, netfilter, Bluetooth HID).
- Enables Docker/container options (namespaces, cgroups, overlayfs, veth, etc.).
- Kernel display name: `Nethunter-Roains-Kernel`.

## Notes

- NetHunter patches for 5.15 CLO kernels are applied from the linked patches repo.
- Flash at your own risk. A bad kernel can bootloop the device. Keep a working recovery and a stock boot image handy.
