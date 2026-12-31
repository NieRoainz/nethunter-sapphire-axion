### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel.string=Nethunter-Roains-Kernel
do.devicecheck=1
do.modules=1
do.systemless=0
do.cleanup=1
do.cleanuponabort=1
device.name1=sapphire
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install

# Redmi Note 13 4G has a split boot layout:
# boot contains the kernel; init_boot contains the generic ramdisk.
# AnyKernel3 resolves BLOCK=boot to the active slot when IS_SLOT_DEVICE=1.
BLOCK=boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

# Save a stock boot backup outside the temporary AnyKernel directory before
# writing anything. BLOCK and SLOT are resolved by ak3-core setup_ak above.
backup_boot() {
  local backup_dir backup_file;
  for backup_dir in /sdcard/Nethunter-Roains-Kernel-backup /tmp/Nethunter-Roains-Kernel-backup; do
    if mkdir -p "$backup_dir" 2>/dev/null; then
      backup_file="$backup_dir/boot$SLOT-stock.img";
      if [ ! -s "$backup_file" ]; then
        dd if="$BLOCK" of="$backup_file" bs=1048576 2>/dev/null || rm -f "$backup_file";
      fi;
      if [ -s "$backup_file" ]; then
        ui_print "Stock boot backup: $backup_file";
        return 0;
      fi;
    fi;
  done;
  return 1;
}
backup_boot || abort "Unable to create a stock boot backup. Aborting...";

# split_boot dumps/splits boot without attempting ramdisk extraction.
# flash_boot rebuilds and writes only boot. Do NOT use dump_boot or
# write_boot: this image has no ramdisk and no other partitions are staged.
split_boot;
flash_boot;

ui_print "Rollback: restore boot$SLOT from the backup path above with dd in recovery.";
