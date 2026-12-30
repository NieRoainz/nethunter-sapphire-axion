### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
properties() { '
kernel.string=Nethunter-Roains-Kernel
do.devicecheck=1
# Install the validated module bundle through AnyKernel3's systemless
# helper-module path for supported Magisk / KernelSU environments.
do.modules=1
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=sapphire
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; }

### AnyKernel install
boot_attributes() {
  set_perm_recursive 0 0 755 644 $RAMDISK/*;
  set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
}

# Redmi Note 13 4G uses a split boot layout: the kernel is in boot,
# while the generic ramdisk is in init_boot. Do NOT unpack boot's
# absent ramdisk; doing so makes AnyKernel3 abort with "No ramdisk found".
BLOCK=boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

# Split and preserve the boot image header/kernel metadata without
# requiring a ramdisk in boot. write_boot replaces only the kernel.
split_boot;
write_boot;
