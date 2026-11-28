#!/system/bin/sh
SKIPUNZIP=0

. "$MODPATH/scripts/detect_device.sh"

CONFIG_DIR="/data/adb/optix"
CONFIG_FILE="$CONFIG_DIR/config.conf"
mkdir -p "$CONFIG_DIR/logs" "$CONFIG_DIR/backup" "$CONFIG_DIR/media" "$MODPATH/custom_media"

# Refresh cached physical screen size during install
_WMS=$(wm size 2>/dev/null | grep -m1 "Physical size:" | sed 's/.*Physical size:[[:space:]]*//')
if [ -n "$_WMS" ]; then
    _W="${_WMS%%x*}"
    _H="${_WMS##*x}"
    case "$_W" in ''|*[!0-9]*) ;; *)
        case "$_H" in ''|*[!0-9]*) ;; *)
            SCREEN_W="$_W"; SCREEN_H="$_H"
            echo "$SCREEN_W $SCREEN_H" > "$CONFIG_DIR/screen_size"
        ;; esac
    ;; esac
fi

ui_print "************************************************"
ui_print "* OptiX v4.0 Omni • Auto-Detect Optimizer      *"
ui_print "************************************************"
ui_print "  Устройство : ${DEV_BRAND} ${DEV_MODEL}"
ui_print "  Платформа  : ${DEV_HW} (Android ${DEV_REL} / SDK ${DEV_SDK})"
ui_print "  Режим ядра : ${DEVICE_MODE}"
ui_print "  Root       : ${ROOT_MGR} | Экран: ${SCREEN_W}x${SCREEN_H}"
ui_print "------------------------------------------------"

# Handle system.prop ONLY on Transsion/MTK (keep Pixel Play Integrity & LTPO 100% clean)
if [ "$DEVICE_MODE" = "transsion_mtk" ] && [ -f "$MODPATH/extras/transsion_system.prop" ]; then
    cp -f "$MODPATH/extras/transsion_system.prop" "$MODPATH/system.prop"
    ui_print "- Активирован системный профиль Transsion / XOS 14"
else
    rm -f "$MODPATH/system.prop"
    ui_print "- Безопасный режим (${DEVICE_MODE}): system.prop не ставится (LTPO & Play Integrity чисты)"
fi

if [ ! -f "$CONFIG_FILE" ]; then
    if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
cat <<'EOF' > "$CONFIG_FILE"
PROFILE=balanced
CPU_GOV=sugov_ext
BIG_MAX_KHZ=2200000
LITTLE_MAX_KHZ=2000000
GPU_MIN_OPP=44
FORCE_HZ=120
SWAPPINESS=35
VFS_PRESSURE=80
ZRAM_ALGO=lz4
IO_SCHED=bfq
READ_AHEAD_KB=256
ANIM_SCALE=0.85
WINDOW_BLUR=false
DEBLOAT_DEEP=true
SMART_PANEL=true
DYNAMIC_BAR=true
ANR_SHIELD=true
ADB_WIFI_5555=true
WEBUI_PORT=8888
BOOTLOOP_PROTECT=true
CUSTOM_BOOTANIM=false
CUSTOM_SHUTDOWN=false
CUSTOM_LOGO=false
EOF
    else
cat <<'EOF' > "$CONFIG_FILE"
PROFILE=balanced
CPU_GOV=auto
FORCE_HZ=auto
SWAPPINESS=60
VFS_PRESSURE=80
IO_SCHED=auto
READ_AHEAD_KB=256
ANIM_SCALE=1.0
WINDOW_BLUR=true
DEBLOAT_DEEP=false
SMART_PANEL=true
DYNAMIC_BAR=true
ANR_SHIELD=false
ADB_WIFI_5555=false
WEBUI_PORT=8888
BOOTLOOP_PROTECT=true
CUSTOM_BOOTANIM=false
CUSTOM_SHUTDOWN=false
CUSTOM_LOGO=false
EOF
    fi
    ui_print "- Создана конфигурация для ${DEVICE_MODE}"
else
    if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
        grep -q "^CPU_GOV=" "$CONFIG_FILE" || echo "CPU_GOV=sugov_ext" >> "$CONFIG_FILE"
        grep -q "^FORCE_HZ=" "$CONFIG_FILE" || echo "FORCE_HZ=120" >> "$CONFIG_FILE"
        grep -q "^ADB_WIFI_5555=" "$CONFIG_FILE" || echo "ADB_WIFI_5555=true" >> "$CONFIG_FILE"
        grep -q "^DEBLOAT_DEEP=" "$CONFIG_FILE" || echo "DEBLOAT_DEEP=true" >> "$CONFIG_FILE"
        grep -q "^ANR_SHIELD=" "$CONFIG_FILE" || echo "ANR_SHIELD=true" >> "$CONFIG_FILE"
    else
        grep -q "^CPU_GOV=" "$CONFIG_FILE" || echo "CPU_GOV=auto" >> "$CONFIG_FILE"
        grep -q "^FORCE_HZ=" "$CONFIG_FILE" || echo "FORCE_HZ=auto" >> "$CONFIG_FILE"
        grep -q "^ADB_WIFI_5555=" "$CONFIG_FILE" || echo "ADB_WIFI_5555=false" >> "$CONFIG_FILE"
        grep -q "^DEBLOAT_DEEP=" "$CONFIG_FILE" || echo "DEBLOAT_DEEP=false" >> "$CONFIG_FILE"
        grep -q "^ANR_SHIELD=" "$CONFIG_FILE" || echo "ANR_SHIELD=false" >> "$CONFIG_FILE"
    fi
    grep -q "^BOOTLOOP_PROTECT=" "$CONFIG_FILE" || echo "BOOTLOOP_PROTECT=true" >> "$CONFIG_FILE"
    grep -q "^CUSTOM_BOOTANIM=" "$CONFIG_FILE" || echo "CUSTOM_BOOTANIM=false" >> "$CONFIG_FILE"
    grep -q "^CUSTOM_SHUTDOWN=" "$CONFIG_FILE" || echo "CUSTOM_SHUTDOWN=false" >> "$CONFIG_FILE"
    grep -q "^CUSTOM_LOGO=" "$CONFIG_FILE" || echo "CUSTOM_LOGO=false" >> "$CONFIG_FILE"
    ui_print "- Конфигурация сохранена и обновлена до v4.0"
fi

echo "0" > "$CONFIG_DIR/boot_count"

mkdir -p "$MODPATH/system/bin"
cp -f "$MODPATH/bin/optix" "$MODPATH/system/bin/optix" 2>/dev/null

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/system/bin/optix" 0 0 0755
set_perm "$MODPATH/bin/optix" 0 0 0755
set_perm_recursive "$MODPATH/scripts" 0 0 0755 0755
set_perm_recursive "$MODPATH/webroot/cgi-bin" 0 0 0755 0755
set_perm_recursive "$MODPATH/custom_media" 0 0 0755 0644

if [ "$HAS_MTK_LOGO" = "true" ]; then
    sh "$MODPATH/scripts/logo_tool.sh" backup >/dev/null 2>&1
    ui_print "- Авто-бэкап MTK Boot Logo готов"
fi

ui_print " "
ui_print "[✓] OptiX v4.0 Omni установлен!"
ui_print "    * WebUI: http://127.0.0.1:8888 или KsuWebUI"
ui_print "************************************************"
