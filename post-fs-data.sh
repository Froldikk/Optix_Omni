#!/system/bin/sh
MODDIR=${0%/*}
CONFIG_DIR="/data/adb/optix"
CONFIG_FILE="$CONFIG_DIR/config.conf"
BOOT_COUNT_FILE="$CONFIG_DIR/boot_count"
LOG_FILE="$CONFIG_DIR/logs/boot.log"

mkdir -p "$CONFIG_DIR/logs"

BOOTLOOP_PROTECT="true"
[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

if [ "$BOOTLOOP_PROTECT" = "true" ]; then
    COUNT=0
    if [ -f "$BOOT_COUNT_FILE" ]; then
        COUNT=$(cat "$BOOT_COUNT_FILE" 2>/dev/null)
        case "$COUNT" in
            ''|*[!0-9]*) COUNT=0 ;;
        esac
    fi

    COUNT=$((COUNT + 1))
    echo "$COUNT" > "$BOOT_COUNT_FILE"
    echo "[$(date)] post-fs-data: Попытка загрузки #$COUNT" >> "$LOG_FILE"

    if [ "$COUNT" -ge 2 ]; then
        {
            echo "[!] ОБНАРУЖЕН БУТЛУП! Модуль автоматически отключен."
            echo "[!] Время инцидента: $(date)"
        } >> "$CONFIG_DIR/logs/bootloop_rescued.log"

        touch "$MODDIR/disable"
        rm -f "$MODDIR/custom_media/bootanimation.zip" "$MODDIR/custom_media/shutdownanimation.zip" \
              "$MODDIR/system/product/media/bootanimation.zip" "$MODDIR/system/product/media/shutdownanimation.zip" \
              "$MODDIR/system/product/media/bootanimation-dark.zip" "$MODDIR/system/media/bootanimation.zip" 2>/dev/null
        echo "0" > "$BOOT_COUNT_FILE"
        [ -d /data/adb/optix ] && [ "$(getprop ro.product.brand | tr 'A-Z' 'a-z')" = "infinix" ] && setprop persist.sys.usb.config mtp,adb
        exit 0
    fi
fi

# Systemless bind custom boot/shutdown animation before SurfaceFlinger & bootanim start
sh "$MODDIR/scripts/bootanim_tool.sh" apply >/dev/null 2>&1

exit 0
