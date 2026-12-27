# NetHunter Kernel Builder — Redmi Note 13 4G (sapphire) with AxionAOSP

GitHub Actions workflow to build a custom **msm-5.15** kernel for **Redmi Note 13 4G (sapphire/sapphiren)** with Kali NetHunter-relevant options enabled.

## How to build

1. Go to the **Actions** tab → **Build NetHunter Kernel (sapphire)** → **Run workflow**.
2. Wait for the build to finish (~30–60 min).
3. Download the **nethunter-sapphire** artifact containing `Image`, modules, and the flashable zip.

## Base kernel source

- `The-Angel-Place-Sapphire/kernel_xiaomi_sapphire` @ `lineage-23.2-7.3` (msm-5.15, CLO-based, matches AxionAOSP/LineageOS 23.2).

## Notes

- NetHunter patches for 5.15 CLO kernels are not provided by the official Kali builder (which ships patches up to 5.4). This build enables the config options required by NetHunter (HID gadget, USB configfs, netfilter, etc.). Full injection support may require additional driver patches.
- Flash at your own risk. A bad kernel can bootloop the device. Keep a working recovery and a stock boot image handy.