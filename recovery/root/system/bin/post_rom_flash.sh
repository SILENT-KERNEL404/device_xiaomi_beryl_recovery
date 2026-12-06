#!/system/bin/sh
# Post-ROM flash hook executed by OrangeFox (/system/bin/post_rom_flash.sh).
# Disables dm-verity and AVB verification flags (0x03 at offset 123) on
# vbmeta partitions so port/custom ROMs do not bootloop on AVB checks.

LOGFILE="/tmp/recovery.log"
TARGET_FLAG="$(printf '\003')"

log_msg() {
    echo "I:post_rom_flash::$1" >> "$LOGFILE"
}

find_by_name_dir() {
    for dir in \
        "/dev/block/bootdevice/by-name" \
        "/dev/block/by-name" \
        "/dev/block/platform/bootdevice/by-name"
    do
        if [ -d "$dir" ]; then
            echo "$dir"
            return 0
        fi
    done
    return 1
}

patch_vbmeta_partition() {
    blk="$1"
    name="$2"

    [ -e "$blk" ] || return 0

    magic="$(dd if="$blk" bs=1 count=4 2>/dev/null)"
    if [ "$magic" != "AVB0" ]; then
        log_msg "Skipping $name ($blk): AVB0 magic not found"
        return 0
    fi

    cur="$(dd if="$blk" bs=1 skip=123 count=1 2>/dev/null)"
    if [ "$cur" = "$TARGET_FLAG" ]; then
        log_msg "$name already has verity + verification disabled (0x03)"
        return 0
    fi

    printf '\003' | dd of="$blk" bs=1 count=1 seek=123 conv=notrunc 2>/dev/null
    verify="$(dd if="$blk" bs=1 skip=123 count=1 2>/dev/null)"
    if [ "$verify" = "$TARGET_FLAG" ]; then
        log_msg "Disabled verity + verification (0x03) on $name"
    else
        log_msg "WARNING: Failed to verify patched flags on $name"
    fi
}

BY_NAME_DIR="$(find_by_name_dir)"
if [ -z "$BY_NAME_DIR" ]; then
    log_msg "by-name block directory not found; skipping vbmeta patch"
    exit 0
fi

for part in \
    vbmeta_a vbmeta_b \
    vbmeta_system_a vbmeta_system_b \
    vbmeta_vendor_a vbmeta_vendor_b \
    vbmeta vbmeta_system vbmeta_vendor
do
    patch_vbmeta_partition "$BY_NAME_DIR/$part" "$part"
done

sync
exit 0
