#!/system/bin/sh
# OptiX v4.1 Omni • MediaTek logo.bin Safe Backup & Zlib Slot Patcher
MODDIR=""
case "$0" in
    */*) _cand=$(cd "${0%/*}/.." 2>/dev/null && pwd); [ -d "$_cand/scripts" ] && MODDIR="$_cand" ;;
esac
if [ -z "$MODDIR" ]; then
    for _d in /data/adb/modules/Optix_Omni /data/adb/modules/infinix_optix /data/adb/modules/*; do
        [ -d "$_d/scripts" ] && [ ! -f "$_d/disable" ] && { MODDIR="$_d"; break; }
    done
fi
if [ -z "$MODDIR" ]; then
    for _d in /data/adb/modules/Optix_Omni /data/adb/modules/infinix_optix /data/adb/modules/*; do
        [ -d "$_d/scripts" ] && { MODDIR="$_d"; break; }
    done
fi

CONFIG_DIR="/data/adb/optix"
BACKUP_DIR="$CONFIG_DIR/backup"
LOG_FILE="$CONFIG_DIR/logs/logo.log"
TMP_DIR="/data/local/tmp/optix_logo_work"

mkdir -p "$BACKUP_DIR" "$CONFIG_DIR/logs"

. "$MODDIR/scripts/detect_device.sh"
BB="$BB_BIN"
[ -z "$BB" ] && BB=$(command -v busybox 2>/dev/null)

if [ "$HAS_MTK_LOGO" != "true" ]; then
    echo "UNSUPPORTED: Boot Logo disabled on $DEVICE_MODE ($DEV_MODEL) for bootloader safety"
    exit 1
fi

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

get_logo_dev() {
    slot=$(getprop ro.boot.slot_suffix 2>/dev/null)
    if [ -n "$slot" ] && [ -e "/dev/block/by-name/logo${slot}" ]; then
        echo "/dev/block/by-name/logo${slot}"
        return 0
    fi
    for p in /dev/block/by-name/logo_a /dev/block/by-name/logo; do
        if [ -e "$p" ]; then
            echo "$p"
            return 0
        fi
    done
    return 1
}

read_u32() {
    # $1=file, $2=byte_offset
    "$BB" od -An -tu4 -j "$2" -N 4 "$1" 2>/dev/null | tr -d ' \n\r'
}

read_hex4() {
    "$BB" od -An -tx1 -j "$2" -N 4 "$1" 2>/dev/null | tr -d ' \n\r'
}

write_u32_le() {
    # $1=uint32, $2=out_file
    val="$1"
    b0=$((val & 255))
    b1=$(((val >> 8) & 255))
    b2=$(((val >> 16) & 255))
    b3=$(((val >> 24) & 255))
    printf "\\$(printf '%03o' "$b0")\\$(printf '%03o' "$b1")\\$(printf '%03o' "$b2")\\$(printf '%03o' "$b3")" >> "$2"
}

copy_bytes() {
    # $1=src, $2=dst(append), $3=skip, $4=count
    [ "$4" -le 0 ] && return 0
    "$BB" dd if="$1" of="$2" bs=65536 iflag=skip_bytes,count_bytes,fullblock oflag=append conv=notrunc skip="$3" count="$4" 2>/dev/null
}

ensure_backup() {
    DEV=$(get_logo_dev) || { log "ERR: logo block not found"; return 1; }
    GZ="$BACKUP_DIR/logo_stock.bin.gz"
    SHA_FILE="$BACKUP_DIR/logo_stock.sha256"

    if [ -f "$GZ" ] && [ -s "$GZ" ]; then
        return 0
    fi

    rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"
    HDR_CHK="$TMP_DIR/hdr.bin"
    "$BB" dd if="$DEV" of="$HDR_CHK" bs=4096 count=1 2>/dev/null
    MAG=$(read_hex4 "$HDR_CHK" 0)
    if [ "$MAG" != "88168858" ]; then
        log "ERR: Invalid MTK logo magic ($MAG) on $DEV"
        rm -rf "$TMP_DIR"
        return 1
    fi
    DSIZE=$(read_u32 "$HDR_CHK" 4)
    NUM=$(read_u32 "$HDR_CHK" 512)
    if [ -z "$DSIZE" ] || [ -z "$NUM" ] || [ "$NUM" -le 0 ] || [ "$NUM" -gt 256 ]; then
        log "ERR: Invalid MTK logo header dsize=$DSIZE num=$NUM"
        rm -rf "$TMP_DIR"
        return 1
    fi

    # Capture payload + cert1/cert2 margin (at least 2MB or rounded up)
    NEED_BYTES=$((512 + DSIZE + 65536))
    [ "$NEED_BYTES" -lt 2097152 ] && NEED_BYTES=2097152
    BLOCKS=$(((NEED_BYTES + 65535) / 65536))

    RAW_BAK="$TMP_DIR/logo_stock.bin"
    "$BB" dd if="$DEV" of="$RAW_BAK" bs=65536 count="$BLOCKS" 2>/dev/null
    sha256sum "$RAW_BAK" | awk '{print $1}' > "$SHA_FILE"
    "$BB" gzip -c "$RAW_BAK" > "${GZ}.tmp" && mv "${GZ}.tmp" "$GZ"
    echo "$BLOCKS" > "$BACKUP_DIR/logo_stock.blocks"
    rm -rf "$TMP_DIR"
    log "Backup created from $DEV (${BLOCKS}x64K blocks)"
    return 0
}

apply_zlib() {
    CHUNK="$1"
    TARGET_OUT="$2"
    [ ! -f "$CHUNK" ] && echo "ERROR: Missing zlib chunk" && return 1

    # Verify zlib RFC1950 header byte (0x78) and size limit
    B0=$("$BB" od -An -tx1 -N 1 "$CHUNK" 2>/dev/null | tr -d ' \n\r')
    NEW_SZ=$(wc -c < "$CHUNK" 2>/dev/null | tr -d ' \n\r')
    if [ "$B0" != "78" ]; then
        echo "ERROR: Invalid zlib header ($B0)"
        return 1
    fi
    if [ -z "$NEW_SZ" ] || [ "$NEW_SZ" -lt 64 ] || [ "$NEW_SZ" -gt 10485760 ]; then
        echo "ERROR: Invalid chunk size ($NEW_SZ)"
        return 1
    fi

    ensure_backup || { echo "ERROR: Backup failed"; return 1; }

    if [ -z "$TARGET_OUT" ]; then
        TARGET_OUT=$(get_logo_dev) || { echo "ERROR: logo partition missing"; return 1; }
        IS_BLK=1
    else
        IS_BLK=0
    fi

    if [ "$IS_BLK" -eq 1 ]; then
        PART_SZ=$(blockdev --getsize64 "$TARGET_OUT" 2>/dev/null || echo 25165824)
    else
        PART_SZ=25165824
    fi

    rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"
    STOCK="$TMP_DIR/stock.bin"
    "$BB" gunzip -c "$BACKUP_DIR/logo_stock.bin.gz" > "$STOCK" || { echo "ERROR: Gunzip backup failed"; rm -rf "$TMP_DIR"; return 1; }

    # Verify backup checksum before modifying
    if [ -f "$BACKUP_DIR/logo_stock.sha256" ]; then
        CUR_SHA=$(sha256sum "$STOCK" | awk '{print $1}')
        EXP_SHA=$(cat "$BACKUP_DIR/logo_stock.sha256")
        if [ "$CUR_SHA" != "$EXP_SHA" ]; then
            echo "ERROR: Backup SHA256 mismatch!"
            rm -rf "$TMP_DIR"
            return 1
        fi
    fi

    NUM=$(read_u32 "$STOCK" 512)
    OLD_BSZ=$(read_u32 "$STOCK" 516)
    [ -z "$NUM" ] || [ -z "$OLD_BSZ" ] && { echo "ERROR: Corrupt stock table"; rm -rf "$TMP_DIR"; return 1; }

    # Dump all NUM offsets (uint32 LE) starting at byte 520
    OFF_LIST=$("$BB" od -An -tu4 -v -j 520 -N $((NUM * 4)) "$STOCK" 2>/dev/null)

    set -- $OFF_LIST
    if [ "$#" -ne "$NUM" ]; then
        echo "ERROR: Offset parse count mismatch ($# vs $NUM)"
        rm -rf "$TMP_DIR"
        return 1
    fi

    # Identify indices matching slot 0 size (slot 0 = LK boot logo, slot 38 = kernel logo on X6833B)
    # Build replacement map cleanly in POSIX sh without arrays
    O0="$1"
    O1="$2"
    LEN0=$((O1 - O0))

    # Extract original chunk 0 SHA256 to match exact duplicates (like slot 38)
    : > "$TMP_DIR/c0.bin"
    copy_bytes "$STOCK" "$TMP_DIR/c0.bin" $((512 + O0)) "$LEN0"
    SHA0=$(sha256sum "$TMP_DIR/c0.bin" | awk '{print $1}')

    # Pass 1: find exact lengths and matching duplicate indices (always idx 0, plus any identical image like 38)
    OUT_IMG="$TMP_DIR/patched.bin"
    : > "$OUT_IMG"

    # Write bytes 0..3 of MTK HDR (magic), placeholder dsize later? Wait: let's compute NEW_BSZ first!
    NEW_BSZ=0
    IDX=0
    DELTA=0
    PREV_OFF=""
    REPS=""

    # Store offsets in a temp table for safe two-pass computation
    echo "$OFF_LIST" | tr ' ' '\n' | grep -E '^[0-9]+$' > "$TMP_DIR/offs.txt"
    TOTAL_ENTRIES=$(wc -l < "$TMP_DIR/offs.txt" | tr -d ' ')
    [ "$TOTAL_ENTRIES" -ne "$NUM" ] && { echo "ERROR: offsets count error"; rm -rf "$TMP_DIR"; return 1; }

    # Compute lengths and replacement mask via awk (outputs: idx old_off old_len replace_flag)
    awk -v old_bsz="$OLD_BSZ" -v len0="$LEN0" '
        { offs[NR-1] = $1 }
        END {
            for (i = 0; i < NR; i++) {
                next_o = (i + 1 < NR) ? offs[i+1] : old_bsz;
                l = next_o - offs[i];
                print i, offs[i], l;
            }
        }
    ' "$TMP_DIR/offs.txt" > "$TMP_DIR/plan.txt"

    # Determine which slots match slot 0 (always 0; and any slot with exact same len0 + sha256)
    : > "$TMP_DIR/final_plan.txt"
    TOTAL_DELTA=0
    while read -r idx o_off o_len; do
        rep=0
        if [ "$idx" -eq 0 ]; then
            rep=1
        elif [ "$o_len" -eq "$LEN0" ]; then
            : > "$TMP_DIR/cx.bin"
            copy_bytes "$STOCK" "$TMP_DIR/cx.bin" $((512 + o_off)) "$o_len"
            SHAX=$(sha256sum "$TMP_DIR/cx.bin" | awk '{print $1}')
            [ "$SHAX" = "$SHA0" ] && rep=1
        fi
        new_off=$((o_off + TOTAL_DELTA))
        if [ "$rep" -eq 1 ]; then
            TOTAL_DELTA=$((TOTAL_DELTA + NEW_SZ - o_len))
        fi
        echo "$idx $o_off $o_len $rep $new_off" >> "$TMP_DIR/final_plan.txt"
    done < "$TMP_DIR/plan.txt"

    NEW_BSZ=$((OLD_BSZ + TOTAL_DELTA))
    FINAL_USED=$((512 + NEW_BSZ))
    if [ "$FINAL_USED" -gt $((PART_SZ - 65536)) ]; then
        echo "ERROR: Patched logo ($FINAL_USED) exceeds partition ($PART_SZ)"
        rm -rf "$TMP_DIR"
        return 1
    fi

    # Build MTK HDR (0..511): [0..3] magic, [4..7] NEW_BSZ, [8..511] stock
    copy_bytes "$STOCK" "$OUT_IMG" 0 4
    write_u32_le "$NEW_BSZ" "$OUT_IMG"
    copy_bytes "$STOCK" "$OUT_IMG" 8 504

    # Build logo table header: [512..515] NUM, [516..519] NEW_BSZ, [520..] new offsets
    write_u32_le "$NUM" "$OUT_IMG"
    write_u32_le "$NEW_BSZ" "$OUT_IMG"
    while read -r idx o_off o_len rep new_off; do
        write_u32_le "$new_off" "$OUT_IMG"
    done < "$TMP_DIR/final_plan.txt"

    # Append payloads (either new compressed chunk or verbatim original slice)
    while read -r idx o_off o_len rep new_off; do
        if [ "$rep" -eq 1 ]; then
            cat "$CHUNK" >> "$OUT_IMG"
        else
            copy_bytes "$STOCK" "$OUT_IMG" $((512 + o_off)) "$o_len"
        fi
    done < "$TMP_DIR/final_plan.txt"

    # Sanity check built image size
    ACTUAL_SZ=$(wc -c < "$OUT_IMG" | tr -d ' \n\r')
    if [ "$ACTUAL_SZ" -ne "$FINAL_USED" ]; then
        echo "ERROR: Built size mismatch ($ACTUAL_SZ != $FINAL_USED)"
        rm -rf "$TMP_DIR"
        return 1
    fi

    # Pad zero bytes cleanly past old cert tail (align to 64K block >= max(backup, previous))
    PAD_BLOCKS=$(((ACTUAL_SZ + 65535) / 65536))
    BAK_BLOCKS=$(cat "$BACKUP_DIR/logo_stock.blocks" 2>/dev/null || echo 32)
    PREV_BLOCKS=$(cat "$BACKUP_DIR/logo_last_blocks" 2>/dev/null || echo 32)
    [ "$PAD_BLOCKS" -lt "$BAK_BLOCKS" ] && PAD_BLOCKS="$BAK_BLOCKS"
    [ "$PAD_BLOCKS" -lt "$PREV_BLOCKS" ] && PAD_BLOCKS="$PREV_BLOCKS"
    TARGET_PADDED=$((PAD_BLOCKS * 65536))
    PAD_REM=$((TARGET_PADDED - ACTUAL_SZ))
    if [ "$PAD_REM" -gt 0 ]; then
        "$BB" dd if=/dev/zero of="$OUT_IMG" bs=1 iflag=count_bytes oflag=append conv=notrunc count="$PAD_REM" 2>/dev/null
    fi

    if [ "$IS_BLK" -eq 1 ]; then
        "$BB" dd if="$OUT_IMG" of="$TARGET_OUT" bs=65536 conv=fsync 2>/dev/null
        sync
        echo "$PAD_BLOCKS" > "$BACKUP_DIR/logo_last_blocks"
        # Save custom chunk for thumbnail/reapply
        cp -f "$CHUNK" "$BACKUP_DIR/custom_logo.zlib"
        if grep -q "^CUSTOM_LOGO=" "$CONFIG_DIR/config.conf" 2>/dev/null; then
            sed -i "s|^CUSTOM_LOGO=.*|CUSTOM_LOGO=true|" "$CONFIG_DIR/config.conf"
        else
            echo "CUSTOM_LOGO=true" >> "$CONFIG_DIR/config.conf"
        fi
        log "Patched boot logo on $TARGET_OUT (NEW_BSZ=$NEW_BSZ, actual=$ACTUAL_SZ)"
    else
        cp -f "$OUT_IMG" "$TARGET_OUT"
        log "Test-built boot logo image to $TARGET_OUT (NEW_BSZ=$NEW_BSZ, actual=$ACTUAL_SZ)"
    fi

    rm -rf "$TMP_DIR"
    echo "OK:NEW_BSZ=$NEW_BSZ"
    return 0
}

restore_stock() {
    DEV=$(get_logo_dev) || { echo "ERROR: logo partition missing"; return 1; }
    GZ="$BACKUP_DIR/logo_stock.bin.gz"
    [ ! -f "$GZ" ] && { echo "ERROR: No stock backup found"; return 1; }

    rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"
    RAW="$TMP_DIR/restore.bin"
    "$BB" gunzip -c "$GZ" > "$RAW" || { rm -rf "$TMP_DIR"; echo "ERROR: Failed to decompress backup"; return 1; }

    if [ -f "$BACKUP_DIR/logo_stock.sha256" ]; then
        CUR_SHA=$(sha256sum "$RAW" | awk '{print $1}')
        EXP_SHA=$(cat "$BACKUP_DIR/logo_stock.sha256")
        [ "$CUR_SHA" != "$EXP_SHA" ] && { rm -rf "$TMP_DIR"; echo "ERROR: Backup SHA256 corrupted"; return 1; }
    fi

    RAW_SZ=$(wc -c < "$RAW" | tr -d ' ')
    LAST_BLK=$(cat "$BACKUP_DIR/logo_last_blocks" 2>/dev/null || echo 32)
    LAST_SZ=$((LAST_BLK * 65536))
    if [ "$LAST_SZ" -gt "$RAW_SZ" ]; then
        "$BB" dd if=/dev/zero of="$RAW" bs=1 iflag=count_bytes oflag=append conv=notrunc count=$((LAST_SZ - RAW_SZ)) 2>/dev/null
    fi

    "$BB" dd if="$RAW" of="$DEV" bs=65536 conv=fsync 2>/dev/null
    sync
    rm -rf "$TMP_DIR"
    rm -f "$BACKUP_DIR/custom_logo.zlib"
    if grep -q "^CUSTOM_LOGO=" "$CONFIG_DIR/config.conf" 2>/dev/null; then
        sed -i "s|^CUSTOM_LOGO=.*|CUSTOM_LOGO=false|" "$CONFIG_DIR/config.conf"
    fi
    log "Restored stock boot logo to $DEV"
    echo "OK:RESTORED"
    return 0
}

extract_slot0() {
    # Streams current slot 0 compressed zlib chunk to stdout
    DEV=$(get_logo_dev) || return 1
    rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"
    HDR="$TMP_DIR/hdr.bin"
    "$BB" dd if="$DEV" of="$HDR" bs=4096 count=1 2>/dev/null
    O0=$(read_u32 "$HDR" 520)
    O1=$(read_u32 "$HDR" 524)
    LEN0=$((O1 - O0))
    [ -z "$O0" ] || [ "$LEN0" -le 0 ] || [ "$LEN0" -gt 12000000 ] && { rm -rf "$TMP_DIR"; return 1; }
    "$BB" dd if="$DEV" bs=65536 iflag=skip_bytes,count_bytes,fullblock skip=$((512 + O0)) count="$LEN0" 2>/dev/null
    rm -rf "$TMP_DIR"
}

case "$1" in
    backup) ensure_backup ;;
    apply) apply_zlib "$2" "$3" ;;
    restore) restore_stock ;;
    extract0) extract_slot0 ;;
    info)
        DEV=$(get_logo_dev)
        HAS_BAK=0
        [ -f "$BACKUP_DIR/logo_stock.bin.gz" ] && HAS_BAK=1
        SLOT=$(getprop ro.boot.slot_suffix 2>/dev/null)
        echo "dev=$DEV slot=$SLOT backup=$HAS_BAK"
        ;;
    *)
        echo "Usage: $0 {backup|apply <file.zlib> [test_out]|restore|extract0|info}"
        exit 1
        ;;
esac
