#!/system/bin/sh
# OptiX v4.1 Omni • Adaptive Screen-State & Anti-Throttle Watcher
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
CONFIG_FILE="/data/adb/optix/config.conf"
PID_FILE="/data/adb/optix/watcher.pid"

echo "$$" > "$PID_FILE"
. "$MODDIR/scripts/detect_device.sh"

find_bl() {
    for f in /sys/class/backlight/*/brightness /sys/class/leds/lcd-backlight/brightness; do
        [ -r "$f" ] && { echo "$f"; return 0; }
    done
    return 1
}

is_screen_on() {
    bl=$(find_bl)
    if [ -n "$bl" ]; then
        val=$(cat "$bl" 2>/dev/null || echo 0)
        case "$val" in ''|*[!0-9]*) val=0 ;; esac
        [ "$val" -gt 0 ] && echo 1 || echo 0
        return 0
    fi
    dumpsys power 2>/dev/null | grep -q "mWakefulness=Awake" && echo 1 || echo 0
}

pick_opp_cap() {
    avail_file="$1"
    cmax="$2"
    target=$((cmax * 65 / 100))
    best=""
    if [ -r "$avail_file" ]; then
        for f in $(cat "$avail_file" 2>/dev/null); do
            case "$f" in ''|*[!0-9]*) continue ;; esac
            if [ "$f" -le "$target" ]; then
                [ -z "$best" ] || [ "$f" -gt "$best" ] && best="$f"
            fi
        done
    fi
    [ -n "$best" ] && echo "$best" || echo "$target"
}

prev=0
prev_prof=""

while true; do
    [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE" 2>/dev/null
    SCR=$(is_screen_on)

    if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
        if [ "$SCR" -eq 1 ]; then
            if [ "$prev" -eq 0 ]; then
                sh "$MODDIR/scripts/apply.sh" kernel_only >/dev/null 2>&1
            else
                cur_gpu=$(cat /sys/kernel/ged/hal/custom_boost_gpu_freq 2>/dev/null)
                cur_up=$(cat /sys/devices/system/cpu/cpufreq/policy0/sugov_ext/up_rate_limit_us 2>/dev/null)
                need=0
                if [ -n "$GPU_MIN_OPP" ] && [ "$GPU_MIN_OPP" != "auto" ] && [ -n "$cur_gpu" ] && [ "$cur_gpu" -gt "$GPU_MIN_OPP" ] 2>/dev/null; then
                    need=1
                fi
                if [ "${CPU_GOV:-sugov_ext}" = "sugov_ext" ] && [ -n "$cur_up" ]; then
                    [ "$PROFILE" = "gaming" ] && [ "$cur_up" != "200" ] && need=1
                    [ "$PROFILE" = "balanced" ] && [ "$cur_up" != "250" ] && need=1
                fi
                [ "$need" -eq 1 ] && sh "$MODDIR/scripts/apply.sh" kernel_only >/dev/null 2>&1
            fi
            prev=1
            sleep 8
        else
            prev=0
            sleep 10
        fi
    else
        # Pixel / AOSP gentle screen-off cap & wake restore
        if [ "$SCR" != "$prev" ] || [ "$PROFILE" != "$prev_prof" ]; then
            if [ "$SCR" -eq 0 ] && [ "$PROFILE" != "battery" ] && [ "$PROFILE" != "powersave" ]; then
                for pol in /sys/devices/system/cpu/cpufreq/policy*; do
                    [ -d "$pol" ] || continue
                    cmax=$(cat "$pol/cpuinfo_max_freq" 2>/dev/null)
                    [ -z "$cmax" ] && continue
                    cap=$(pick_opp_cap "$pol/scaling_available_frequencies" "$cmax")
                    [ -w "$pol/scaling_max_freq" ] && echo "$cap" > "$pol/scaling_max_freq" 2>/dev/null
                done
            else
                sh "$MODDIR/scripts/apply.sh" kernel_only >/dev/null 2>&1
            fi
            prev="$SCR"
            prev_prof="$PROFILE"
        fi
        sleep 8
    fi
done
