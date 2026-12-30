# Third-party source notices

## RTL8XXXU / RTL8188FU backport

- Repository: https://github.com/KareemAksh/android-gki-wifi-injection
- Pinned commit: `e17efc7e23eb89bbf90f1c6b04bcb8512a35d571`
- Source directory used by CI: `driver/`
- License: GPL-2.0 (see the upstream repository's `LICENSE` file).
- Purpose: build the source-provided RTL8188F-capable `rtl8xxxu.ko` against this project's pinned 5.15.223 kernel and its generated `Module.symvers`.

The build downloads this exact source revision at CI time. It does not copy upstream prebuilt modules. The resulting module is packaged for manual testing only; automatic loading and Qualcomm Wi-Fi stack replacement remain disabled until verified on the target AxionAOSP build.

All upstream copyright notices and license files remain in the fetched source checkout used for compilation.
