#!/system/bin/sh
# OptiX v4.1 Omni • Universal BootAnimation & ShutdownAnimation Manager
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
CONFIG_FILE="$CONFIG_DIR/config.conf"
MEDIA_STORE="$CONFIG_DIR/media"
MOD_MEDIA="$MODDIR/custom_media"
LOG_FILE="$CONFIG_DIR/logs/bootanim.log"

mkdir -p "$MEDIA_STORE" "$MOD_MEDIA" "$CONFIG_DIR/logs"
. "$MODDIR/scripts/detect_device.sh"

BB="$BB_BIN"
[ -z "$BB" ] && BB="busybox"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

set_cfg() {
    k="$1"; v="$2"
    if grep -q "^${k}=" "$CONFIG_FILE" 2>/dev/null; then
        sed -i "s|^${k}=.*|${k}=${v}|" "$CONFIG_FILE"
    else
        echo "${k}=${v}" >> "$CONFIG_FILE"
    fi
}

check_zip() {
    z="$1"
    [ ! -s "$z" ] && return 1
    "$BB" unzip -t "$z" >/dev/null 2>&1 || return 1
    "$BB" unzip -l "$z" 2>/dev/null | grep -qE "[[:space:]]desc\.txt$" || return 1
    return 0
}

mirror_target_path() {
    # Maps /product/media/bootanimation.zip -> $MODDIR/system/product/media/bootanimation.zip
    # Maps /system/media/bootanimation.zip  -> $MODDIR/system/media/bootanimation.zip
    case "$1" in
        /system/*) echo "${MODDIR}${1}" ;;
        *)         echo "${MODDIR}/system${1}" ;;
    esac
}

mount_pair() {
    src="$1"
    real_dst="$2"
    [ -z "$real_dst" ] && return 0
    mir_dst=$(mirror_target_path "$real_dst")
    mkdir -p "$(dirname "$mir_dst")"
    cp -f "$src" "$mir_dst"
    chmod 0644 "$mir_dst"
    chcon u:object_r:system_file:s0 "$mir_dst" 2>/dev/null
    if [ -e "$real_dst" ]; then
        umount "$real_dst" 2>/dev/null
        mount -o bind "$src" "$real_dst" 2>/dev/null
    fi
}

unmount_pair() {
    real_dst="$1"
    [ -z "$real_dst" ] && return 0
    mir_dst=$(mirror_target_path "$real_dst")
    [ -e "$real_dst" ] && umount "$real_dst" 2>/dev/null
    rm -f "$mir_dst"
}

apply_mounts() {
    CUSTOM_BOOTANIM="false"
    CUSTOM_SHUTDOWN="false"
    [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE" 2>/dev/null

    chmod 0755 "$MOD_MEDIA" 2>/dev/null
    chcon -R u:object_r:system_file:s0 "$MOD_MEDIA" 2>/dev/null

    # 1. Bootanimation (both regular and dark theme variant on Pixel)
    if [ "$CUSTOM_BOOTANIM" = "true" ] && [ -s "$MEDIA_STORE/custom_bootanim.zip" ]; then
        cp -f "$MEDIA_STORE/custom_bootanim.zip" "$MOD_MEDIA/bootanimation.zip"
        chmod 0644 "$MOD_MEDIA/bootanimation.zip"
        chcon u:object_r:system_file:s0 "$MOD_MEDIA/bootanimation.zip" 2>/dev/null
        mount_pair "$MOD_MEDIA/bootanimation.zip" "$BOOTANIM_PATH"
        [ -n "$BOOTANIM_DARK_PATH" ] && mount_pair "$MOD_MEDIA/bootanimation.zip" "$BOOTANIM_DARK_PATH"
        log "Mounted custom bootanimation.zip on $BOOTANIM_PATH"
    else
        unmount_pair "$BOOTANIM_PATH"
        [ -n "$BOOTANIM_DARK_PATH" ] && unmount_pair "$BOOTANIM_DARK_PATH"
        rm -f "$MOD_MEDIA/bootanimation.zip"
    fi

    # 2. Shutdown animation
    if [ "$CUSTOM_SHUTDOWN" = "true" ] && [ -s "$MEDIA_STORE/custom_shutdown.zip" ] && [ -n "$SHUTDOWN_PATH" ]; then
        cp -f "$MEDIA_STORE/custom_shutdown.zip" "$MOD_MEDIA/shutdownanimation.zip"
        chmod 0644 "$MOD_MEDIA/shutdownanimation.zip"
        chcon u:object_r:system_file:s0 "$MOD_MEDIA/shutdownanimation.zip" 2>/dev/null
        mount_pair "$MOD_MEDIA/shutdownanimation.zip" "$SHUTDOWN_PATH"
        log "Mounted custom shutdownanimation.zip on $SHUTDOWN_PATH"
    else
        [ -n "$SHUTDOWN_PATH" ] && unmount_pair "$SHUTDOWN_PATH"
        rm -f "$MOD_MEDIA/shutdownanimation.zip"
    fi
}

install_zip() {
    KIND="$1"
    SRC="$2"
    check_zip "$SRC" || { echo "ERROR: Invalid ZIP or missing desc.txt"; return 1; }

    DESC_INFO=$("$BB" unzip -p "$SRC" desc.txt 2>/dev/null | head -n 1)
    [ -z "$DESC_INFO" ] && { echo "ERROR: Empty desc.txt"; return 1; }

    if [ "$KIND" = "shutdown" ]; then
        cp -f "$SRC" "$MEDIA_STORE/custom_shutdown.zip"
        set_cfg "CUSTOM_SHUTDOWN" "true"
    else
        cp -f "$SRC" "$MEDIA_STORE/custom_bootanim.zip"
        set_cfg "CUSTOM_BOOTANIM" "true"
    fi
    apply_mounts
    echo "OK:INSTALLED"
    return 0
}

restore_stock() {
    KIND="$1"
    if [ "$KIND" = "shutdown" ]; then
        set_cfg "CUSTOM_SHUTDOWN" "false"
        rm -f "$MEDIA_STORE/custom_shutdown.zip"
    else
        set_cfg "CUSTOM_BOOTANIM" "false"
        rm -f "$MEDIA_STORE/custom_bootanim.zip"
    fi
    apply_mounts
    log "Restored stock $KIND animation"
    echo "OK:RESTORED"
    return 0
}

preview_bootanim() {
    apply_mounts
    (
        setprop service.bootanim.exit 0
        setprop ctl.start bootanim
        sleep 6
        setprop service.bootanim.exit 1
        setprop ctl.stop bootanim
    ) >/dev/null 2>&1 &
    echo "OK:PREVIEW_STARTED"
}

case "$1" in
    apply) apply_mounts ;;
    install) install_zip "boot" "$2" ;;
    install_shutdown) install_zip "shutdown" "$2" ;;
    restore) restore_stock "${2:-boot}" ;;
    preview) preview_bootanim ;;
    status)
        BA_MOUNTED=0
        mount | grep -q "$BOOTANIM_PATH" && BA_MOUNTED=1
        BA_DESC=$("$BB" unzip -p "$BOOTANIM_PATH" desc.txt 2>/dev/null | head -n 1)
        echo "path=$BOOTANIM_PATH mounted=$BA_MOUNTED desc=\"$BA_DESC\""
        ;;
    *)
        echo "Usage: $0 {apply|install <zip>|install_shutdown <zip>|restore [boot|shutdown]|preview|status}"
        exit 1
        ;;
esac
