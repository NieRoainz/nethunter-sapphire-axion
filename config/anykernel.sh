### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
properties() { '
kernel.string=Nethunter-Roains-Kernel
do.devicecheck=1
do.modules=0
do.systemless=0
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

# Redmi Note 13 4G has a split boot layout:
# boot contains the kernel; init_boot contains the generic ramdisk.
# split_boot dumps and splits boot WITHOUT attempting ramdisk extraction.
BLOCK=/dev/block/bootdevice/by-name/boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

# Only replace the kernel payload. Do not call dump_boot (requires ramdisk)
# or write_boot (repackages ramdisk and flashes optional generic partitions).
split_boot;
flash_boot;
