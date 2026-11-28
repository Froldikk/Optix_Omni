#!/system/bin/sh
CONFIG_FILE="/data/adb/optix/config.conf"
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

NEW_PROFILE="$1"
[ -z "$NEW_PROFILE" ] && exit 1

. "$MODDIR/scripts/detect_device.sh"

set_cfg() {
    key="$1"; val="$2"
    if grep -q "^${key}=" "$CONFIG_FILE" 2>/dev/null; then
        sed -i "s|^${key}=.*|${key}=${val}|" "$CONFIG_FILE"
    else
        echo "${key}=${val}" >> "$CONFIG_FILE"
    fi
}

if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
    case "$NEW_PROFILE" in
        gaming|performance)
            set_cfg "PROFILE" "gaming"
            set_cfg "CPU_GOV" "sugov_ext"
            set_cfg "BIG_MAX_KHZ" "2200000"
            set_cfg "LITTLE_MAX_KHZ" "2000000"
            set_cfg "GPU_MIN_OPP" "22"
            set_cfg "SWAPPINESS" "30"
            set_cfg "VFS_PRESSURE" "80"
            set_cfg "IO_SCHED" "mq-deadline"
            set_cfg "READ_AHEAD_KB" "512"
            ;;
        battery|powersave)
            set_cfg "PROFILE" "battery"
            set_cfg "CPU_GOV" "sugov_ext"
            set_cfg "BIG_MAX_KHZ" "1800000"
            set_cfg "LITTLE_MAX_KHZ" "1700000"
            set_cfg "GPU_MIN_OPP" "44"
            set_cfg "SWAPPINESS" "60"
            set_cfg "VFS_PRESSURE" "100"
            set_cfg "IO_SCHED" "bfq"
            set_cfg "READ_AHEAD_KB" "128"
            ;;
        balanced)
            set_cfg "PROFILE" "balanced"
            set_cfg "CPU_GOV" "sugov_ext"
            set_cfg "BIG_MAX_KHZ" "2200000"
            set_cfg "LITTLE_MAX_KHZ" "2000000"
            set_cfg "GPU_MIN_OPP" "44"
            set_cfg "SWAPPINESS" "35"
            set_cfg "VFS_PRESSURE" "80"
            set_cfg "IO_SCHED" "bfq"
            set_cfg "READ_AHEAD_KB" "256"
            ;;
        *) exit 1 ;;
    esac
else
    case "$NEW_PROFILE" in
        gaming|performance)
            set_cfg "PROFILE" "gaming"
            set_cfg "CPU_GOV" "auto"
            set_cfg "SWAPPINESS" "40"
            set_cfg "VFS_PRESSURE" "50"
            set_cfg "IO_SCHED" "auto"
            set_cfg "READ_AHEAD_KB" "512"
            ;;
        battery|powersave)
            set_cfg "PROFILE" "battery"
            set_cfg "CPU_GOV" "auto"
            set_cfg "SWAPPINESS" "80"
            set_cfg "VFS_PRESSURE" "100"
            set_cfg "IO_SCHED" "auto"
            set_cfg "READ_AHEAD_KB" "128"
            ;;
        balanced)
            set_cfg "PROFILE" "balanced"
            set_cfg "CPU_GOV" "auto"
            set_cfg "SWAPPINESS" "60"
            set_cfg "VFS_PRESSURE" "80"
            set_cfg "IO_SCHED" "auto"
            set_cfg "READ_AHEAD_KB" "256"
            ;;
        *) exit 1 ;;
    esac
fi

sh "$MODDIR/scripts/apply.sh" kernel_only
exit 0
