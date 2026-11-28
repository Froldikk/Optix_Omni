#!/system/bin/sh
MODDIR=${0%/*}
CONFIG_DIR="/data/adb/optix"
CONFIG_FILE="$CONFIG_DIR/config.conf"
PID_FILE="$CONFIG_DIR/httpd.pid"

. "$MODDIR/scripts/detect_device.sh"
[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

if ! pgrep -f "httpd -p 8888" >/dev/null 2>&1; then
    if [ -x "$BB_BIN" ]; then
        "$BB_BIN" httpd -p 8888 -h "$MODDIR/webroot"
        pgrep -f "httpd -p 8888" | head -n 1 > "$PID_FILE"
    fi
fi

if ! pgrep -f "optix.*watcher\.sh" >/dev/null 2>&1; then
    nohup sh "$MODDIR/scripts/watcher.sh" >/dev/null 2>&1 &
fi

am start -a android.intent.action.VIEW -d "http://127.0.0.1:8888" >/dev/null 2>&1
echo "Устройство: $DEV_MODEL ($DEVICE_MODE) | Профиль: ${PROFILE:-balanced}"
echo "Панель управления: http://127.0.0.1:8888 (или откройте KsuWebUI / MMRL)"
exit 0
