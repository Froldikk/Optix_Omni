#!/system/bin/sh
MODDIR=${0%/*}
CONFIG_DIR="/data/adb/optix"
LOG_FILE="$CONFIG_DIR/logs/boot.log"
PID_FILE="$CONFIG_DIR/httpd.pid"

mkdir -p "$CONFIG_DIR/logs"

until [ "$(getprop sys.boot_completed)" = "1" ]; do
    sleep 2
done

sleep 4

# Успешная загрузка — сброс счетчика защиты от бутлупа
echo "0" > "$CONFIG_DIR/boot_count"
echo "[$(date)] service.sh: Система загружена, Bootloop Protector сброшен в 0." >> "$LOG_FILE"

# Ограничить размер лога (не более 200 строк)
for lf in "$LOG_FILE" "$CONFIG_DIR/logs/apply.log"; do
    if [ -f "$lf" ] && [ "$(wc -l < "$lf" 2>/dev/null || echo 0)" -gt 200 ]; then
        tail -n 100 "$lf" > "${lf}.tmp" && mv "${lf}.tmp" "$lf"
    fi
done

# Применение оптимизаций и ANR Shield
sh "$MODDIR/scripts/apply.sh"

# Запуск WebUI (Busybox HTTPD с поддержкой CGI)
if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$OLD_PID" ] && kill -9 "$OLD_PID" 2>/dev/null
fi
pkill -f "httpd -p 8888" 2>/dev/null

. "$MODDIR/scripts/detect_device.sh"
BUSYBOX="$BB_BIN"

if [ -x "$BUSYBOX" ]; then
    "$BUSYBOX" httpd -p 8888 -h "$MODDIR/webroot"
    pgrep -f "httpd -p 8888" | head -n 1 > "$PID_FILE"
    echo "[$(date)] service.sh: WebUI сервер запущен на :8888 ($BUSYBOX)" >> "$LOG_FILE"
fi

# Запуск фонового наблюдателя
pkill -f "optix.*watcher\.sh" 2>/dev/null
nohup sh "$MODDIR/scripts/watcher.sh" >/dev/null 2>&1 &

cmd notification post -S bigtext -t "OptiX v4.1 • ${DEV_MODEL:-Android}" "TagOptix" "Режим: ${DEVICE_MODE} | WebUI: http://127.0.0.1:8888" 2>/dev/null
exit 0
