#!/system/bin/sh
# OptiX v4.1 Omni • Adaptive Kernel, UI & Vendor Engine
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
LOG_FILE="/data/adb/optix/logs/apply.log"
MODE="$1"

mkdir -p /data/adb/optix/logs
. "$MODDIR/scripts/detect_device.sh"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
}

wval() {
    [ -w "$1" ] && echo "$2" > "$1" 2>/dev/null
}

pick_gov() {
    avail="$1"
    shift
    for g in "$@"; do
        for a in $avail; do
            [ "$a" = "$g" ] && { echo "$g"; return 0; }
        done
    done
    return 1
}

pick_freq_cap() {
    avail_file="$1"
    pct="$2"
    cmin="$3"
    cmax="$4"
    target=$((cmax * pct / 100))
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

# Defaults matched to detected device mode
if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
    PROFILE="balanced"; CPU_GOV="sugov_ext"; BIG_MAX_KHZ="2200000"; LITTLE_MAX_KHZ="2000000"
    GPU_MIN_OPP="44"; FORCE_HZ="120"; SWAPPINESS="35"; VFS_PRESSURE="80"
    IO_SCHED="bfq"; READ_AHEAD_KB="256"; ANIM_SCALE="0.85"; WINDOW_BLUR="false"
    DEBLOAT_DEEP="true"; SMART_PANEL="true"; DYNAMIC_BAR="true"; ANR_SHIELD="true"; ADB_WIFI_5555="true"
else
    PROFILE="balanced"; CPU_GOV="auto"; BIG_MAX_KHZ=""; LITTLE_MAX_KHZ=""
    GPU_MIN_OPP="auto"; FORCE_HZ="auto"; SWAPPINESS="60"; VFS_PRESSURE="80"
    IO_SCHED="auto"; READ_AHEAD_KB="256"; ANIM_SCALE="1.0"; WINDOW_BLUR="true"
    DEBLOAT_DEEP="false"; SMART_PANEL="true"; DYNAMIC_BAR="true"; ANR_SHIELD="false"; ADB_WIFI_5555="false"
fi

[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
log "=== Применение ($DEVICE_MODE | $DEV_MODEL | Профиль: $PROFILE | Gov: $CPU_GOV) ==="

# --- 1. CPU Clusters ---
if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
    for pol in /sys/devices/system/cpu/cpufreq/policy0 /sys/devices/system/cpu/cpufreq/policy6; do
        [ -d "$pol" ] || continue
        [ "$CPU_GOV" != "auto" ] && wval "$pol/scaling_governor" "$CPU_GOV"
    done

    case "$PROFILE" in
        gaming|performance)
            LITTLE_MIN="900000"; BIG_MIN="1100000"; UP_RATE="200"; DOWN_RATE="15000"
            UCLAMP_TOP_MIN="50"; UCLAMP_FG_MIN="15"; UCLAMP_BG_MAX="25"; LATENCY_SENS="1"
            BG_CPUS="0-2"; GPU_MARGIN="170"
            ;;
        battery|powersave)
            LITTLE_MIN="500000"; BIG_MIN="725000"; UP_RATE="2500"; DOWN_RATE="500"
            UCLAMP_TOP_MIN="0"; UCLAMP_FG_MIN="0"; UCLAMP_BG_MAX="20"; LATENCY_SENS="0"
            BG_CPUS="0-3"; GPU_MARGIN="110"
            ;;
        *)
            LITTLE_MIN="500000"; BIG_MIN="725000"; UP_RATE="250"; DOWN_RATE="8000"
            UCLAMP_TOP_MIN="20"; UCLAMP_FG_MIN="10"; UCLAMP_BG_MAX="35"; LATENCY_SENS="1"
            BG_CPUS="0-3"; GPU_MARGIN="150"
            ;;
    esac

    if [ -d /sys/devices/system/cpu/cpufreq/policy0 ]; then
        wval /sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq "$LITTLE_MIN"
        wval /sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq "$LITTLE_MAX_KHZ"
        wval /sys/devices/system/cpu/cpufreq/policy0/sugov_ext/up_rate_limit_us "$UP_RATE"
        wval /sys/devices/system/cpu/cpufreq/policy0/sugov_ext/down_rate_limit_us "$DOWN_RATE"
    fi
    if [ -d /sys/devices/system/cpu/cpufreq/policy6 ]; then
        wval /sys/devices/system/cpu/cpufreq/policy6/scaling_min_freq "$BIG_MIN"
        wval /sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq "$BIG_MAX_KHZ"
        wval /sys/devices/system/cpu/cpufreq/policy6/sugov_ext/up_rate_limit_us "$UP_RATE"
        wval /sys/devices/system/cpu/cpufreq/policy6/sugov_ext/down_rate_limit_us "$DOWN_RATE"
    fi
else
    # Universal Dynamic Cluster Engine (Google Pixel Tensor 2/3-cluster & AOSP)
    case "$PROFILE" in
        gaming|performance)
            UP_RATE="250"; DOWN_RATE="15000"
            UCLAMP_TOP_MIN="30"; UCLAMP_FG_MIN="10"; UCLAMP_BG_MAX="35"; LATENCY_SENS="1"
            ;;
        battery|powersave)
            UP_RATE="4000"; DOWN_RATE="500"
            UCLAMP_TOP_MIN="0"; UCLAMP_FG_MIN="0"; UCLAMP_BG_MAX="30"; LATENCY_SENS="0"
            ;;
        *)
            UP_RATE="500"; DOWN_RATE="5000"
            UCLAMP_TOP_MIN="0"; UCLAMP_FG_MIN="0"; UCLAMP_BG_MAX="50"; LATENCY_SENS="1"
            ;;
    esac

    for pol in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -d "$pol" ] || continue
        avail_gov=$(cat "$pol/scaling_available_governors" 2>/dev/null)
        cmin=$(cat "$pol/cpuinfo_min_freq" 2>/dev/null)
        cmax=$(cat "$pol/cpuinfo_max_freq" 2>/dev/null)
        [ -z "$cmin" ] || [ -z "$cmax" ] && continue

        chosen=""
        if [ -n "$CPU_GOV" ] && [ "$CPU_GOV" != "auto" ]; then
            chosen=$(pick_gov "$avail_gov" "$CPU_GOV")
        fi
        [ -z "$chosen" ] && chosen=$(pick_gov "$avail_gov" pixel_schedutil schedutil walt interactive)
        [ -n "$chosen" ] && wval "$pol/scaling_governor" "$chosen"

        if [ "$PROFILE" = "battery" ] || [ "$PROFILE" = "powersave" ]; then
            cap=$(pick_freq_cap "$pol/scaling_available_frequencies" 72 "$cmin" "$cmax")
            wval "$pol/scaling_min_freq" "$cmin"
            wval "$pol/scaling_max_freq" "$cap"
        else
            wval "$pol/scaling_min_freq" "$cmin"
            wval "$pol/scaling_max_freq" "$cmax"
        fi

        for gd in "$pol/schedutil" "$pol/pixel_schedutil" "$pol/walt"; do
            if [ -d "$gd" ]; then
                wval "$gd/up_rate_limit_us" "$UP_RATE"
                wval "$gd/down_rate_limit_us" "$DOWN_RATE"
                wval "$gd/rate_limit_us" "$UP_RATE"
            fi
        done
    done
fi

# --- 2. EAS UCLAMP & Dynamic CPUSETS ---
if [ -d /dev/cpuctl/top-app ]; then
    wval /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive "$LATENCY_SENS"
    wval /dev/cpuctl/top-app/cpu.uclamp.min "$UCLAMP_TOP_MIN"
    wval /dev/cpuctl/top-app/cpu.uclamp.max max
fi
[ -d /dev/cpuctl/foreground ] && wval /dev/cpuctl/foreground/cpu.uclamp.min "$UCLAMP_FG_MIN"
[ -d /dev/cpuctl/background ] && wval /dev/cpuctl/background/cpu.uclamp.max "$UCLAMP_BG_MAX"

if [ -d /dev/cpuset ]; then
    CPU_PRESENT=$(cat /sys/devices/system/cpu/present 2>/dev/null)
    LITTLE_CPUS=$(cat /sys/devices/system/cpu/cpufreq/policy0/related_cpus 2>/dev/null | tr ' ' ',')
    if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
        wval /dev/cpuset/top-app/cpus "${CPU_PRESENT:-0-7}"
        wval /dev/cpuset/foreground/cpus "${CPU_PRESENT:-0-7}"
        wval /dev/cpuset/background/cpus "$BG_CPUS"
        wval /dev/cpuset/system-background/cpus "$BG_CPUS"
        wval /dev/cpuset/anibooster/cpus "6-7"
    else
        [ -n "$CPU_PRESENT" ] && wval /dev/cpuset/top-app/cpus "$CPU_PRESENT"
        [ -n "$LITTLE_CPUS" ] && wval /dev/cpuset/background/cpus "$LITTLE_CPUS"
    fi
fi

# --- 3. GPU (MTK GED vs Pixel/AOSP Devfreq) ---
if [ "$HAS_GED" = "true" ]; then
    wval /sys/kernel/ged/hal/custom_upbound_gpu_freq 0
    [ "$GPU_MIN_OPP" != "auto" ] && wval /sys/kernel/ged/hal/custom_boost_gpu_freq "$GPU_MIN_OPP"
    [ -n "$GPU_MARGIN" ] && wval /sys/kernel/ged/hal/dvfs_margin_value "$GPU_MARGIN"
    wval /sys/kernel/fpsgo/common/fpsgo_enable 1
elif [ -n "$GPU_DEVFREQ" ] && [ -r "$GPU_DEVFREQ/available_frequencies" ]; then
    gmin=""
    gmax=""
    for f in $(cat "$GPU_DEVFREQ/available_frequencies" 2>/dev/null); do
        case "$f" in ''|*[!0-9]*) continue ;; esac
        [ -z "$gmin" ] || [ "$f" -lt "$gmin" ] && gmin="$f"
        [ -z "$gmax" ] || [ "$f" -gt "$gmax" ] && gmax="$f"
    done
    if [ -n "$gmin" ] && [ -n "$gmax" ]; then
        case "$PROFILE" in
            battery|powersave)
                gcap=$(pick_freq_cap "$GPU_DEVFREQ/available_frequencies" 65 "$gmin" "$gmax")
                wval "$GPU_DEVFREQ/min_freq" "$gmin"
                wval "$GPU_DEVFREQ/max_freq" "$gcap"
                ;;
            gaming|performance)
                gfloor=$(pick_freq_cap "$GPU_DEVFREQ/available_frequencies" 35 "$gmin" "$gmax")
                wval "$GPU_DEVFREQ/max_freq" "$gmax"
                wval "$GPU_DEVFREQ/min_freq" "$gfloor"
                ;;
            *)
                wval "$GPU_DEVFREQ/min_freq" "$gmin"
                wval "$GPU_DEVFREQ/max_freq" "$gmax"
                ;;
        esac
    fi
fi

# --- 4. VM & Storage I/O ---
wval /proc/sys/vm/swappiness "${SWAPPINESS:-60}"
wval /proc/sys/vm/vfs_cache_pressure "${VFS_PRESSURE:-80}"
if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
    wval /proc/sys/vm/dirty_ratio 20
    wval /proc/sys/vm/dirty_background_ratio 5
    wval /proc/sys/vm/page-cluster 0
fi

for blk in /sys/block/sd* /sys/block/mmcblk*; do
    [ -d "$blk/queue" ] || continue
    if [ -n "$IO_SCHED" ] && [ "$IO_SCHED" != "auto" ] && [ -r "$blk/queue/scheduler" ]; then
        grep -qw "$IO_SCHED" "$blk/queue/scheduler" 2>/dev/null && wval "$blk/queue/scheduler" "$IO_SCHED"
    fi
    wval "$blk/queue/read_ahead_kb" "${READ_AHEAD_KB:-256}"
    wval "$blk/queue/iostats" 0
    wval "$blk/queue/add_random" 0
done

# --- 5. Display, Animations & Blur ---
if [ "$MODE" != "kernel_only" ]; then
    if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
        case "$FORCE_HZ" in
            120|90|60)
                settings put system min_refresh_rate "${FORCE_HZ}.0" 2>/dev/null
                settings put system peak_refresh_rate "${FORCE_HZ}.0" 2>/dev/null
                settings put system tran_refresh_mode "$FORCE_HZ" 2>/dev/null
                settings put system last_tran_refresh_mode_in_refresh_setting "$FORCE_HZ" 2>/dev/null
                settings put system tran_need_recovery_refresh_mode "$FORCE_HZ" 2>/dev/null
                ;;
            auto)
                settings put system min_refresh_rate 60.0 2>/dev/null
                settings put system peak_refresh_rate 120.0 2>/dev/null
                settings put system tran_refresh_mode 0 2>/dev/null
                ;;
        esac
        device_config put activity_manager max_cached_processes 36 >/dev/null 2>&1
    else
        # Pixel LTPO-safe refresh control (auto deletes overrides)
        case "$FORCE_HZ" in
            120|90|60)
                settings put system min_refresh_rate "${FORCE_HZ}.0" 2>/dev/null
                settings put system peak_refresh_rate "${FORCE_HZ}.0" 2>/dev/null
                ;;
            auto|*)
                settings delete system min_refresh_rate >/dev/null 2>&1
                settings delete system peak_refresh_rate >/dev/null 2>&1
                ;;
        esac
    fi

    if [ -n "$ANIM_SCALE" ]; then
        [ "$ANIM_SCALE" = "0" ] && ANIM_SCALE="0.0"
        settings put global window_animation_scale "$ANIM_SCALE" 2>/dev/null
        settings put global transition_animation_scale "$ANIM_SCALE" 2>/dev/null
        settings put global animator_duration_scale "$ANIM_SCALE" 2>/dev/null
        if [ "$DEVICE_MODE" = "transsion_mtk" ] && [ "$DEV_SDK" = "34" ]; then
            service call window 40 i32 0 f "$ANIM_SCALE" >/dev/null 2>&1
            service call window 40 i32 1 f "$ANIM_SCALE" >/dev/null 2>&1
            service call window 40 i32 2 f "$ANIM_SCALE" >/dev/null 2>&1
        fi
    fi

    if [ "$WINDOW_BLUR" = "true" ]; then
        settings put global disable_window_blurs 0 2>/dev/null
        cmd window disable-blur false >/dev/null 2>&1
    else
        settings put global disable_window_blurs 1 2>/dev/null
        cmd window disable-blur true >/dev/null 2>&1
    fi
fi

# --- 6. Transsion-Only: ANR Shield, Debloat & Panels ---
if [ "$DEVICE_MODE" = "transsion_mtk" ] && [ "$MODE" != "kernel_only" ] && [ "$MODE" != "fast" ]; then
    if [ "$ANR_SHIELD" = "true" ]; then
        pm enable com.transsion.kolun.aiservice >/dev/null 2>&1
        dumpsys deviceidle whitelist +com.transsion.kolun.aiservice +com.transsion.XOSLauncher +com.android.systemui >/dev/null 2>&1
        am set-standby-bucket com.transsion.kolun.aiservice active >/dev/null 2>&1
        appops set com.transsion.kolun.aiservice RUN_IN_BACKGROUND allow >/dev/null 2>&1
        appops set com.transsion.kolun.aiservice RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1
        if ! pidof com.transsion.kolun.aiservice >/dev/null 2>&1; then
            am start-service -a com.transsion.island.action.ALIVE_SERVICE -p com.transsion.kolun.aiservice >/dev/null 2>&1
        fi
    fi

    if [ "$DEBLOAT_DEEP" = "true" ]; then
        for pkg in \
            com.transsion.statisticalsales com.transsion.magazineservice.xos com.transsion.uxdetector \
            com.transsion.cloudserver com.transsion.nephilim com.transsion.agingfunction \
            com.transsion.repaircard com.transsion.iotcard com.transsion.iotservice \
            com.transsion.healthlife com.transsion.sru com.transsion.succ com.transsion.tabe \
            com.transsion.hamal com.transsion.zahooc com.transsion.chromecustomization \
            com.transsion.aftersalecalibrationtool com.transsion.tranfacmode com.transsion.trancare \
            com.transsion.kolun.assistant com.transsion.phonemaster com.hoffnung com.idea.questionnaire \
            com.skyroam.silverhelper com.reallytek.wg com.westalgo.factorycamera com.debug.loggerui \
            com.mediatek.mdmlsample com.mediatek.ygps com.google.mainline.telemetry \
            com.google.android.apps.wellbeing com.google.android.ondevicepersonalization.services \
            com.google.android.federatedcompute com.google.android.adservices.api com.google.android.feedback \
            com.google.android.printservice.recommendation com.google.android.apps.safetyhub \
            com.google.android.videos com.google.android.apps.tachyon; do
            pm disable-user --user 0 "$pkg" >/dev/null 2>&1
        done
    fi

    if [ "$SMART_PANEL" = "false" ]; then
        pm disable-user --user 0 com.transsion.smartpanel >/dev/null 2>&1
    else
        pm enable com.transsion.smartpanel >/dev/null 2>&1
    fi

    if [ "$DYNAMIC_BAR" = "false" ]; then
        pm disable-user --user 0 com.transsion.dynamicbar >/dev/null 2>&1
    else
        pm enable com.transsion.dynamicbar >/dev/null 2>&1
    fi
fi

# --- 7. Wi-Fi ADB (:5555) ---
if [ "$MODE" != "kernel_only" ]; then
    cur_adb_port=$(getprop service.adb.tcp.port)
    if [ "$ADB_WIFI_5555" = "true" ]; then
        if [ "$cur_adb_port" != "5555" ]; then
            setprop service.adb.tcp.port 5555
            stop adbd; start adbd
            log "ADB Wi-Fi: активирован порт 5555"
        fi
    elif [ "$ADB_WIFI_5555" = "false" ] && [ "$cur_adb_port" = "5555" ]; then
        setprop service.adb.tcp.port -1
        stop adbd; start adbd
        log "ADB Wi-Fi: порт 5555 отключен"
    fi
fi

log "Настройки применены успешно!"
exit 0
