#!/system/bin/sh
# OptiX v4.1 Omni • Device-Aware CGI API (HTTP + KsuWebUI)
MODDIR=""
case "$0" in
    */*) _cand=$(cd "${0%/*}/../.." 2>/dev/null && pwd); [ -d "$_cand/scripts" ] && MODDIR="$_cand" ;;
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
LOG_DIR="/data/adb/optix/logs"

. "$MODDIR/scripts/detect_device.sh"
BB="$BB_BIN"
[ -z "$BB" ] && BB=$(command -v busybox 2>/dev/null)

# Parse QUERY_STRING
ACTION=""
VALUE=""
KEY=""
VAL=""
OP=""
PID_ARG=""
PKG_ARG=""
OLD_IFS="$IFS"
IFS='&'
for pair in $QUERY_STRING; do
    k="${pair%%=*}"
    v="${pair#*=}"
    case "$k" in
        action) ACTION="$v" ;;
        value) VALUE="$v" ;;
        key) KEY="$v" ;;
        val) VAL="$v" ;;
        op) OP="$v" ;;
        pid) PID_ARG="$v" ;;
        pkg) PKG_ARG="$v" ;;
    esac
done
IFS="$OLD_IFS"

if [ "$ACTION" = "logo_thumb" ]; then
    printf "Content-Type: application/octet-stream\r\n"
    printf "Cache-Control: no-store, no-cache\r\n"
    printf "Access-Control-Allow-Origin: *\r\n\r\n"
    sh "$MODDIR/scripts/logo_tool.sh" extract0 2>/dev/null
    exit 0
fi

printf "Content-Type: application/json; charset=utf-8\r\n"
printf "Cache-Control: no-store, no-cache\r\n"
printf "Access-Control-Allow-Origin: *\r\n\r\n"

set_cfg() {
    k="$1"; v="$2"
    if grep -q "^${k}=" "$CONFIG_FILE" 2>/dev/null; then
        sed -i "s|^${k}=.*|${k}=${v}|" "$CONFIG_FILE"
    else
        echo "${k}=${v}" >> "$CONFIG_FILE"
    fi
}

json_esc() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n\r\t' '   '
}

fmt_temp_auto() {
    v="$1"
    case "$v" in ''|*[!0-9-]*) echo "0.0"; return ;; esac
    [ "$v" -lt 0 ] && v=$(( -v ))
    if [ "$v" -gt 1000 ]; then
        echo "$((v / 1000)).$(((v % 1000) / 100))"
    elif [ "$v" -gt 120 ]; then
        echo "$((v / 10)).$((v % 10))"
    else
        echo "${v}.0"
    fi
}

find_blk() {
    for d in /sys/block/sda /sys/block/mmcblk0 /sys/block/sdb; do
        [ -d "$d/queue" ] && [ -r "$d/queue/scheduler" ] && { echo "$d"; return 0; }
    done
    return 1
}

case "$ACTION" in
    adb_info)
        adb_port=$(netstat -tlpn 2>/dev/null | awk '/adbd/ && /LISTEN/ { split($4, a, ":"); print a[length(a)]; exit }')
        [ -z "$adb_port" ] && adb_port=0
        printf '%s\n' "{\"ok\":true,\"model\":\"$(json_esc "$DEV_MODEL")\",\"mode\":\"$DEVICE_MODE\",\"adb_port\":$adb_port}"
        ;;

    logo_thumb_b64)
        if [ "$HAS_MTK_LOGO" = "true" ]; then
            B64=$(sh "$MODDIR/scripts/logo_tool.sh" extract0 2>/dev/null | "$BB" base64 2>/dev/null | tr -d '\n\r ')
            printf '%s\n' "{\"ok\":true,\"b64\":\"$B64\"}"
        else
            printf '%s\n' "{\"ok\":false,\"error\":\"unsupported\"}"
        fi
        ;;

    status)
        [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

        # CPU Load counters
        read -r _ u n s i io irq sirq _ < /proc/stat
        cpu_total=$((u + n + s + i + io + irq + sirq))
        cpu_idle=$((i + io))

        # Dynamic CPU Clusters
        POLICIES=$(ls -d /sys/devices/system/cpu/cpufreq/policy* 2>/dev/null | sort -t y -k 2 -n)
        CL_JSON="["
        CL_IDX=0; FIRST=1
        GOV0=""; GOV_TOP=""; MAX0_MHZ=0; MAXTOP_MHZ=0; ALL_GOVS=""
        for pol in $POLICIES; do
            [ -d "$pol" ] || continue
            pname="${pol##*/}"
            rcpus=$(cat "$pol/related_cpus" 2>/dev/null)
            cur=$(cat "$pol/scaling_cur_freq" 2>/dev/null || echo 0)
            smax=$(cat "$pol/scaling_max_freq" 2>/dev/null || echo 0)
            hmax=$(cat "$pol/cpuinfo_max_freq" 2>/dev/null || echo 0)
            gov=$(cat "$pol/scaling_governor" 2>/dev/null || echo "schedutil")
            ag=$(cat "$pol/scaling_available_governors" 2>/dev/null)
            [ "$CL_IDX" -eq 0 ] && { GOV0="$gov"; MAX0_MHZ=$((hmax / 1000)); ALL_GOVS="$ag"; }
            GOV_TOP="$gov"; MAXTOP_MHZ=$((hmax / 1000))
            case "$CL_IDX" in
                0) role="LITTLE" ;;
                1) role=$([ "$DEVICE_MODE" = "transsion_mtk" ] && echo "BIG" || echo "MID/BIG") ;;
                *) role="PRIME" ;;
            esac
            [ "$FIRST" -eq 0 ] && CL_JSON="$CL_JSON,"
            FIRST=0
            CL_JSON="$CL_JSON{\"policy\":\"$pname\",\"role\":\"$role\",\"cpus\":\"$rcpus\",\"cur\":$((cur / 1000)),\"max\":$((smax / 1000)),\"hw_max\":$((hmax / 1000)),\"gov\":\"$gov\"}"
            CL_IDX=$((CL_IDX + 1))
        done
        CL_JSON="$CL_JSON]"

        # Dynamic Per-Core telemetry
        CORES_ARR="["
        CORES_OBJ="["
        FIRST=1
        for cid in $(ls -d /sys/devices/system/cpu/cpu[0-9]* 2>/dev/null | sed 's/.*cpu//' | sort -n); do
            cd="/sys/devices/system/cpu/cpu$cid"
            onl=$(cat "$cd/online" 2>/dev/null || echo 1)
            [ "$cid" = "0" ] && onl=1
            ccur=$(cat "$cd/cpufreq/scaling_cur_freq" 2>/dev/null || echo 0)
            chmax=$(cat "$cd/cpufreq/cpuinfo_max_freq" 2>/dev/null || echo 2000000)
            cmhz=$((ccur / 1000))
            cmaxmhz=$((chmax / 1000))
            [ "$FIRST" -eq 0 ] && { CORES_ARR="$CORES_ARR,"; CORES_OBJ="$CORES_OBJ,"; }
            FIRST=0
            CORES_ARR="$CORES_ARR$cmhz"
            CORES_OBJ="$CORES_OBJ{\"id\":$cid,\"cur\":$cmhz,\"hw_max\":$cmaxmhz,\"online\":$onl}"
        done
        CORES_ARR="$CORES_ARR]"
        CORES_OBJ="$CORES_OBJ]"

        # Thermal sensors (cached per model)
        THERM_MAP="/data/adb/optix/thermal_map"
        if [ ! -f "$THERM_MAP" ] || ! grep -q "MODEL=$DEV_MODEL" "$THERM_MAP" 2>/dev/null; then
            echo "# MODEL=$DEV_MODEL" > "$THERM_MAP"
            for z in /sys/class/thermal/thermal_zone*; do
                [ -d "$z" ] || continue
                zt=$(cat "$z/type" 2>/dev/null)
                case "$zt" in
                    soc_max|*soc*) echo "TZ_SOC=$z/temp" >> "$THERM_MAP" ;;
                    cpu_big1|*BIG*|*MID*) echo "TZ_BIG=$z/temp" >> "$THERM_MAP" ;;
                    gpu1|*G3D*|*gpu*|*mali*) echo "TZ_GPU=$z/temp" >> "$THERM_MAP" ;;
                    battery) echo "TZ_BAT=$z/temp" >> "$THERM_MAP" ;;
                esac
            done
        fi
        TZ_SOC=""; TZ_BIG=""; TZ_GPU=""; TZ_BAT=""
        . "$THERM_MAP" 2>/dev/null
        t_soc=$([ -n "$TZ_SOC" ] && fmt_temp_auto "$(cat "$TZ_SOC" 2>/dev/null)" || echo "0.0")
        t_big=$([ -n "$TZ_BIG" ] && fmt_temp_auto "$(cat "$TZ_BIG" 2>/dev/null)" || echo "0.0")
        t_gpu=$([ -n "$TZ_GPU" ] && fmt_temp_auto "$(cat "$TZ_GPU" 2>/dev/null)" || echo "0.0")
        t_bat=$([ -n "$TZ_BAT" ] && fmt_temp_auto "$(cat "$TZ_BAT" 2>/dev/null)" || fmt_temp_auto "$(cat /sys/class/power_supply/battery/temp 2>/dev/null)")
        [ "$t_soc" = "0.0" ] && [ "$t_big" != "0.0" ] && t_soc="$t_big"

        # Battery
        bat_cap=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null || echo 0)
        bat_status=$(cat /sys/class/power_supply/battery/status 2>/dev/null || echo "Unknown")
        bat_curr=$(cat /sys/class/power_supply/battery/current_now 2>/dev/null || echo 0)
        bat_volt=$(cat /sys/class/power_supply/battery/voltage_now 2>/dev/null || echo 0)
        case "$bat_curr" in ''|*[!0-9-]*) bat_curr=0 ;; esac
        case "$bat_volt" in ''|*[!0-9-]*) bat_volt=0 ;; esac
        [ "$bat_curr" -gt 10000 ] || [ "$bat_curr" -lt -10000 ] && bat_curr_ma=$((bat_curr / 1000)) || bat_curr_ma="$bat_curr"
        [ "$bat_volt" -gt 10000 ] && bat_volt_mv=$((bat_volt / 1000)) || bat_volt_mv="$bat_volt"

        # GPU telemetry (GED or Devfreq)
        gpu_mhz=0; gpu_max_mhz=0; gpu_util=-1; gpu_boost_opp="auto"
        if [ "$HAS_GED" = "true" ]; then
            read -r _ gpu_khz < /sys/kernel/ged/hal/current_freqency 2>/dev/null
            case "$gpu_khz" in ''|*[!0-9]*) gpu_khz=0 ;; esac
            gpu_mhz=$((gpu_khz / 1000))
            gpu_max_mhz=1100
            read -r gpu_util _ < /sys/kernel/ged/hal/gpu_utilization 2>/dev/null
            [ -z "$gpu_util" ] && gpu_util=0
            gpu_boost_opp=$(cat /sys/kernel/ged/hal/custom_boost_gpu_freq 2>/dev/null || echo 44)
        elif [ -n "$GPU_DEVFREQ" ]; then
            gcur=$(cat "$GPU_DEVFREQ/cur_freq" 2>/dev/null || echo 0)
            gmax=$(cat "$GPU_DEVFREQ/max_freq" 2>/dev/null || echo 0)
            case "$gcur" in ''|*[!0-9]*) gcur=0 ;; esac
            case "$gmax" in ''|*[!0-9]*) gmax=0 ;; esac
            [ "$gcur" -gt 1000000 ] && gpu_mhz=$((gcur / 1000000)) || gpu_mhz=$((gcur / 1000))
            [ "$gmax" -gt 1000000 ] && gpu_max_mhz=$((gmax / 1000000)) || gpu_max_mhz=$((gmax / 1000))
        fi

        # Memory & ZRAM
        eval "$(awk '
            /^MemTotal:/ { printf "mt=%d\n", $2 }
            /^MemAvailable:/ { printf "ma=%d\n", $2 }
            /^Cached:/ { printf "mc=%d\n", $2 }
        ' /proc/meminfo)"
        ram_total_mb=$((mt / 1024))
        ram_avail_mb=$((ma / 1024))
        ram_used_mb=$((ram_total_mb - ram_avail_mb))
        ram_cached_mb=$((mc / 1024))

        read -r z_orig z_compr z_mem _ < /sys/block/zram0/mm_stat 2>/dev/null
        [ -z "$z_orig" ] && z_orig=0
        [ -z "$z_mem" ] && z_mem=0
        z_orig_mb=$(echo "$z_orig" | awk '{printf "%d", $1 / 1048576}')
        z_mem_mb=$(echo "$z_mem" | awk '{printf "%d", $1 / 1048576}')
        z_disk_bytes=$(cat /sys/block/zram0/disksize 2>/dev/null || echo 0)
        z_disk_mb=$(echo "$z_disk_bytes" | awk '{printf "%d", $1 / 1048576}')
        z_algo_active=$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' /sys/block/zram0/comp_algorithm 2>/dev/null)
        swappiness=$(cat /proc/sys/vm/swappiness 2>/dev/null || echo 60)
        vfs_press=$(cat /proc/sys/vm/vfs_cache_pressure 2>/dev/null || echo 80)

        # Storage UFS/MMC
        BLK_D=$(find_blk)
        io_active="unknown"; io_avail=""; ra_active=256
        if [ -n "$BLK_D" ]; then
            RAW_IO=$(cat "$BLK_D/queue/scheduler" 2>/dev/null)
            io_active=$(echo "$RAW_IO" | sed -n 's/.*\[\([^]]*\)\].*/\1/p')
            io_avail=$(echo "$RAW_IO" | tr -d '[]' | xargs)
            ra_active=$(cat "$BLK_D/queue/read_ahead_kb" 2>/dev/null || echo 256)
        fi

        # Active Refresh Rate
        hz_line=$(dumpsys display 2>/dev/null | grep -m 1 'mActiveSfDisplayMode=')
        hz_active=$(echo "$hz_line" | sed -n 's/.*refreshRate=\([0-9]*\).*/\1/p')
        [ -z "$hz_active" ] && [ "$DEVICE_MODE" = "transsion_mtk" ] && hz_active=$(settings get system tran_refresh_mode 2>/dev/null)
        [ -z "$hz_active" ] && hz_active="LTPO"

        # Health & vendor status
        boot_cnt=$(cat /data/adb/optix/boot_count 2>/dev/null || echo 0)
        rescued=0
        [ -f "$LOG_DIR/bootloop_rescued.log" ] && rescued=$(wc -l < "$LOG_DIR/bootloop_rescued.log" 2>/dev/null)
        kolun_alive=false
        [ "$DEVICE_MODE" = "transsion_mtk" ] && pidof com.transsion.kolun.aiservice >/dev/null 2>&1 && kolun_alive=true
        deny_enforced=false
        [ "$ROOT_MGR" = "Magisk" ] && magisk --denylist status 2>&1 | grep -qi "enforced" && deny_enforced=true
        adb_port=$(netstat -tlpn 2>/dev/null | awk '/adbd/ && /LISTEN/ { split($4, a, ":"); print a[length(a)]; exit }')
        [ -z "$adb_port" ] && adb_port=0

        cat <<EOF
{
  "ok": true,
  "device": {
    "brand": "$(json_esc "$DEV_BRAND")",
    "model": "$(json_esc "$DEV_MODEL")",
    "soc": "$(json_esc "$DEV_HW")",
    "android": "$(json_esc "$DEV_REL")",
    "sdk": "$(json_esc "$DEV_SDK")",
    "root": "$ROOT_MGR",
    "mode": "$DEVICE_MODE",
    "screen_w": $SCREEN_W,
    "screen_h": $SCREEN_H,
    "has_mtk_logo": $HAS_MTK_LOGO,
    "has_ged": $HAS_GED,
    "avail_govs": "$(json_esc "$ALL_GOVS")"
  },
  "clusters": $CL_JSON,
  "cores_detail": $CORES_OBJ,
  "cpu_total": $cpu_total,
  "cpu_idle": $cpu_idle,
  "cores": $CORES_ARR,
  "gov0": "$GOV0",
  "gov6": "$GOV_TOP",
  "max0_mhz": $MAX0_MHZ,
  "max6_mhz": $MAXTOP_MHZ,
  "temp_soc": $t_soc,
  "temp_cpu_big": $t_big,
  "temp_gpu": $t_gpu,
  "temp_bat": $t_bat,
  "bat_cap": $bat_cap,
  "bat_status": "$(json_esc "$bat_status")",
  "bat_curr_ma": $bat_curr_ma,
  "bat_volt_mv": $bat_volt_mv,
  "gpu_mhz": $gpu_mhz,
  "gpu_max_mhz": $gpu_max_mhz,
  "gpu_util": $gpu_util,
  "gpu_boost_opp": "$gpu_boost_opp",
  "ram_total_mb": $ram_total_mb,
  "ram_used_mb": $ram_used_mb,
  "ram_avail_mb": $ram_avail_mb,
  "ram_cached_mb": $ram_cached_mb,
  "zram_orig_mb": $z_orig_mb,
  "zram_mem_mb": $z_mem_mb,
  "zram_disk_mb": $z_disk_mb,
  "zram_algo": "$(json_esc "$z_algo_active")",
  "swappiness": $swappiness,
  "vfs_pressure": $vfs_press,
  "io_sched": "$(json_esc "$io_active")",
  "io_avail": "$(json_esc "$io_avail")",
  "read_ahead_kb": $ra_active,
  "hz_active": "$hz_active",
  "boot_count": $boot_cnt,
  "boot_rescued": $rescued,
  "kolun_alive": $kolun_alive,
  "denylist_enforced": $deny_enforced,
  "adb_port": $adb_port,
  "cfg": {
    "profile": "$PROFILE",
    "cpu_gov": "$CPU_GOV",
    "big_max_khz": "${BIG_MAX_KHZ:-2200000}",
    "little_max_khz": "${LITTLE_MAX_KHZ:-2000000}",
    "gpu_min_opp": "${GPU_MIN_OPP:-auto}",
    "force_hz": "${FORCE_HZ:-auto}",
    "swappiness": "${SWAPPINESS:-60}",
    "vfs_pressure": "${VFS_PRESSURE:-80}",
    "io_sched": "${IO_SCHED:-auto}",
    "read_ahead_kb": "${READ_AHEAD_KB:-256}",
    "anim_scale": "$([ "$ANIM_SCALE" = "0" ] && echo "0.0" || echo "${ANIM_SCALE:-1.0}")",
    "window_blur": "${WINDOW_BLUR:-false}",
    "debloat_deep": "${DEBLOAT_DEEP:-false}",
    "smart_panel": "${SMART_PANEL:-true}",
    "dynamic_bar": "${DYNAMIC_BAR:-true}",
    "anr_shield": "${ANR_SHIELD:-false}",
    "adb_wifi_5555": "${ADB_WIFI_5555:-false}"
  }
}
EOF
        ;;

    set_profile)
        case "$VALUE" in
            balanced|gaming|battery)
                sh "$MODDIR/scripts/set_profile.sh" "$VALUE" >/dev/null 2>&1
                echo "{\"ok\":true,\"profile\":\"$VALUE\"}"
                ;;
            *) echo "{\"ok\":false,\"error\":\"invalid_profile\"}" ;;
        esac
        ;;

    set_param)
        valid=0
        case "$KEY" in
            CPU_GOV)
                case "$VAL" in auto|sugov_ext|pixel_schedutil|schedutil|walt|interactive|conservative|powersave|performance) valid=1 ;; esac ;;
            BIG_MAX_KHZ)
                case "$VAL" in 2200000|2000000|1800000|1500000|1200000) valid=1 ;; esac ;;
            LITTLE_MAX_KHZ)
                case "$VAL" in 2000000|1800000|1700000|1500000) valid=1 ;; esac ;;
            GPU_MIN_OPP)
                case "$VAL" in auto|44|32|22|12|0) valid=1 ;; esac ;;
            FORCE_HZ)
                case "$VAL" in 120|90|60|auto) valid=1 ;; esac ;;
            SWAPPINESS)
                case "$VAL" in 20|30|35|45|60|80|100) valid=1 ;; esac ;;
            VFS_PRESSURE)
                case "$VAL" in 50|80|100|120) valid=1 ;; esac ;;
            IO_SCHED)
                case "$VAL" in auto|bfq|mq-deadline|kyber|none) valid=1 ;; esac ;;
            READ_AHEAD_KB)
                case "$VAL" in 128|256|512) valid=1 ;; esac ;;
            ANIM_SCALE)
                case "$VAL" in 0|0.0|0.5|0.75|0.85|1.0) [ "$VAL" = "0" ] && VAL="0.0"; valid=1 ;; esac ;;
            WINDOW_BLUR|DEBLOAT_DEEP|SMART_PANEL|DYNAMIC_BAR|ANR_SHIELD|ADB_WIFI_5555)
                case "$VAL" in true|false) valid=1 ;; esac ;;
        esac

        if [ "$valid" -eq 1 ]; then
            set_cfg "$KEY" "$VAL"
            case "$KEY" in
                FORCE_HZ|ANIM_SCALE|WINDOW_BLUR|ADB_WIFI_5555) sh "$MODDIR/scripts/apply.sh" fast >/dev/null 2>&1 ;;
                ANR_SHIELD|DEBLOAT_DEEP|SMART_PANEL|DYNAMIC_BAR) sh "$MODDIR/scripts/apply.sh" >/dev/null 2>&1 ;;
                *) sh "$MODDIR/scripts/apply.sh" kernel_only >/dev/null 2>&1 ;;
            esac
            printf '%s\n' "{\"ok\":true,\"key\":\"$KEY\",\"val\":\"$VAL\"}"
        else
            printf '%s\n' "{\"ok\":false,\"error\":\"invalid_param\"}"
        fi
        ;;

    fix_anr)
        if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
            set_cfg "ANR_SHIELD" "true"
            sh "$MODDIR/scripts/apply.sh" >/dev/null 2>&1
            sm fstrim >/dev/null 2>&1
            printf '%s\n' "{\"ok\":true,\"message\":\"OxygenBus и XOSLauncher защищены, выполнен TRIM памяти.\"}"
        else
            sh "$MODDIR/scripts/apply.sh" >/dev/null 2>&1
            sm fstrim >/dev/null 2>&1
            printf '%s\n' "{\"ok\":true,\"message\":\"Настройки переприменены и выполнен FSTrim памяти.\"}"
        fi
        ;;

    drop_cache)
        sync
        echo 1 > /proc/sys/vm/drop_caches 2>/dev/null
        printf '%s\n' "{\"ok\":true,\"message\":\"Кэш страниц безопасно очищен.\"}"
        ;;

    compile_ui)
        CNT=0
        for ui in com.android.systemui com.transsion.XOSLauncher com.google.android.apps.nexuslauncher com.android.launcher3 com.android.settings com.google.android.inputmethod.latin com.google.android.permissioncontroller; do
            if pm path "$ui" >/dev/null 2>&1; then
                cmd package compile -m speed "$ui" >/dev/null 2>&1 && CNT=$((CNT + 1))
            fi
        done
        printf '%s\n' "{\"ok\":true,\"message\":\"Скомпилировано системных пакетов UI (AOT Speed): $CNT шт.\"}"
        ;;

    logs)
        json_escape_file() {
            [ -f "$1" ] && tail -n "$2" "$1" 2>/dev/null | sed 's/\\/\\\\/g;s/"/\\"/g;s/\r//g' | awk '{printf "%s\\n", $0}'
        }
        boot_txt=$(json_escape_file "$LOG_DIR/boot.log" 15)
        apply_txt=$(json_escape_file "$LOG_DIR/apply.log" 20)
        rescue_txt=$(json_escape_file "$LOG_DIR/bootloop_rescued.log" 10)
        [ -z "$rescue_txt" ] && rescue_txt="Инцидентов бутлупа не зафиксировано."
        printf '%s\n' "{\"ok\":true,\"boot\":\"$boot_txt\",\"apply\":\"$apply_txt\",\"rescue\":\"$rescue_txt\"}"
        ;;

    verify)
        [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
        v_gov=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor 2>/dev/null)
        v_up=$(cat /sys/devices/system/cpu/cpufreq/policy0/sugov_ext/up_rate_limit_us 2>/dev/null)
        [ -z "$v_up" ] && v_up=$(cat /sys/devices/system/cpu/cpufreq/policy0/schedutil/up_rate_limit_us 2>/dev/null)
        [ -z "$v_up" ] && v_up=$(cat /sys/devices/system/cpu/cpufreq/policy0/pixel_schedutil/up_rate_limit_us 2>/dev/null)
        top_pol=$(ls -d /sys/devices/system/cpu/cpufreq/policy* 2>/dev/null | sort -t y -k 2 -n | tail -n 1)
        v_min6=$(cat "$top_pol/scaling_min_freq" 2>/dev/null || echo 0)
        v_uclamp_lat=$(cat /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive 2>/dev/null || echo 0)
        v_cpuset_bg=$(cat /dev/cpuset/background/cpus 2>/dev/null)
        v_gpu_opp=""; v_gpu_margin=""
        if [ "$HAS_GED" = "true" ]; then
            v_gpu_opp=$(cat /sys/kernel/ged/hal/custom_boost_gpu_freq 2>/dev/null)
            v_gpu_margin=$(cat /sys/kernel/ged/hal/dvfs_margin_value 2>/dev/null)
        fi
        v_swap=$(cat /proc/sys/vm/swappiness 2>/dev/null)
        BLK_D=$(find_blk)
        v_sched=$([ -n "$BLK_D" ] && sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$BLK_D/queue/scheduler" 2>/dev/null)
        v_ra=$([ -n "$BLK_D" ] && cat "$BLK_D/queue/read_ahead_kb" 2>/dev/null)
        v_hz=$(settings get system min_refresh_rate 2>/dev/null)
        [ "$v_hz" = "null" ] || [ -z "$v_hz" ] && v_hz="LTPO (Auto)"
        v_kolun=0
        [ "$DEVICE_MODE" = "transsion_mtk" ] && pidof com.transsion.kolun.aiservice >/dev/null 2>&1 && v_kolun=1
        v_watch=$(pgrep -f "optix.*watcher\.sh" >/dev/null 2>&1 && echo 1 || echo 0)
        v_boot=$(cat /data/adb/optix/boot_count 2>/dev/null || echo 0)
        v_max_cached=$(device_config get activity_manager max_cached_processes 2>/dev/null || echo "Stock")
        v_disabled=$(pm list packages -d 2>/dev/null | wc -l | tr -d ' ')
        v_cl=$(ls -d /sys/devices/system/cpu/cpufreq/policy* 2>/dev/null | wc -l | tr -d ' ')
        v_cores=$(ls -d /sys/devices/system/cpu/cpu[0-9]* 2>/dev/null | wc -l | tr -d ' ')

        cat <<EOF
{
  "ok": true,
  "mode": "$DEVICE_MODE",
  "model": "$(json_esc "$DEV_MODEL")",
  "clusters": ${v_cl:-0},
  "cores": ${v_cores:-0},
  "profile": "${PROFILE:-balanced}",
  "gov": "$v_gov",
  "up_rate_us": "$v_up",
  "big_min_mhz": "$((v_min6 / 1000))",
  "uclamp_lat": "$v_uclamp_lat",
  "cpuset_bg": "$v_cpuset_bg",
  "gpu_opp": "$v_gpu_opp",
  "gpu_margin": "$v_gpu_margin",
  "swappiness": "$v_swap",
  "io_sched": "$v_sched",
  "read_ahead": "$v_ra",
  "min_hz": "$v_hz",
  "max_cached": "$v_max_cached",
  "disabled_pkgs": $v_disabled,
  "kolun": $v_kolun,
  "watcher": $v_watch,
  "boot_count": $v_boot
}
EOF
        ;;

    boot_status)
        [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
        logo_slot="${DEV_SLOT:-_a}"
        has_bak=false
        [ -f /data/adb/optix/backup/logo_stock.bin.gz ] && has_bak=true
        ba_mounted=false
        mount | grep -q "$BOOTANIM_PATH" && ba_mounted=true
        sd_mounted=false
        [ -n "$SHUTDOWN_PATH" ] && mount | grep -q "$SHUTDOWN_PATH" && sd_mounted=true
        lc=$([ "$CUSTOM_LOGO" = "true" ] && echo true || echo false)
        bc=$([ "$CUSTOM_BOOTANIM" = "true" ] && echo true || echo false)
        sc=$([ "$CUSTOM_SHUTDOWN" = "true" ] && echo true || echo false)
        ba_desc=$("$BB" unzip -p "$BOOTANIM_PATH" desc.txt 2>/dev/null | head -n 1 | tr -d '\r')
        cat <<EOF
{
  "ok": true,
  "has_mtk_logo": $HAS_MTK_LOGO,
  "bootanim_path": "$(json_esc "$BOOTANIM_PATH")",
  "shutdown_avail": $([ -n "$SHUTDOWN_PATH" ] && echo true || echo false),
  "screen_w": $SCREEN_W,
  "screen_h": $SCREEN_H,
  "logo_slot": "$logo_slot",
  "logo_custom": $lc,
  "logo_backup": $has_bak,
  "bootanim_custom": $bc,
  "bootanim_mounted": $ba_mounted,
  "bootanim_desc": "$(json_esc "$ba_desc")",
  "shutdown_custom": $sc,
  "shutdown_mounted": $sd_mounted
}
EOF
        ;;

    logo_restore)
        OUT=$(sh "$MODDIR/scripts/logo_tool.sh" restore 2>&1)
        RC=$?
        CLEAN=$(json_esc "$OUT")
        if [ "$RC" -eq 0 ]; then
            printf '%s\n' "{\"ok\":true,\"message\":\"Стоковое Boot Logo восстановлено!\"}"
        else
            printf '%s\n' "{\"ok\":false,\"message\":\"$CLEAN\"}"
        fi
        ;;

    bootanim_restore)
        kind="${VALUE:-boot}"
        OUT=$(sh "$MODDIR/scripts/bootanim_tool.sh" restore "$kind" 2>&1)
        RC=$?
        CLEAN=$(json_esc "$OUT")
        if [ "$RC" -eq 0 ]; then
            printf '%s\n' "{\"ok\":true,\"message\":\"Стоковая анимация ($kind) восстановлена!\"}"
        else
            printf '%s\n' "{\"ok\":false,\"message\":\"$CLEAN\"}"
        fi
        ;;

    bootanim_preview)
        sh "$MODDIR/scripts/bootanim_tool.sh" preview >/dev/null 2>&1
        printf '%s\n' "{\"ok\":true,\"message\":\"Превью запущено на экране телефона (6 сек)...\"}"
        ;;

    ram_tree)
        [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
        read -r _ _ z_mem _ < /sys/block/zram0/mm_stat 2>/dev/null
        read -r z_orig _ _ < /sys/block/zram0/mm_stat 2>/dev/null
        [ -z "$z_mem" ] && z_mem=0
        [ -z "$z_orig" ] && z_orig=0
        z_mem_mb=$(echo "$z_mem" | awk '{printf "%d", $1 / 1048576}')
        z_orig_mb=$(echo "$z_orig" | awk '{printf "%d", $1 / 1048576}')

        MEM_JSON=$(awk -v zmem="$z_mem_mb" -v zorig="$z_orig_mb" '
        /^MemTotal:/        { tot=$2 }
        /^MemFree:/         { free=$2 }
        /^MemAvailable:/    { avail=$2 }
        /^Buffers:/         { buf=$2 }
        /^Active\(file\):/  { afile=$2 }
        /^Inactive\(file\):/{ ifile=$2 }
        /^AnonPages:/       { anon=$2 }
        /^SReclaimable:/    { srec=$2 }
        /^SUnreclaim:/      { sunrec=$2 }
        /^KernelStack:/     { kstack=$2 }
        /^ShadowCallStack:/ { scs=$2 }
        /^PageTables:/      { ptbl=$2 }
        /^VmallocUsed:/     { vmalloc=$2 }
        /^Percpu:/          { pcpu=$2 }
        /^Unevictable:/     { unev=$2 }
        END {
            tot_m = int(tot / 1024);
            free_m = int(free / 1024);
            avail_m = int(avail / 1024);
            anon_m = int(anon / 1024);
            fcache_m = int((afile + ifile + buf + srec) / 1024);
            kern_m = int((sunrec + kstack + scs + ptbl + vmalloc + pcpu + unev) / 1024);
            gdma_m = tot_m - free_m - anon_m - fcache_m - kern_m - zmem;
            if (gdma_m < 0) gdma_m = 0;
            printf "{\"tot\":%d,\"free\":%d,\"avail\":%d,\"anon\":%d,\"fcache\":%d,\"kern\":%d,\"zram_mem\":%d,\"zram_orig\":%d,\"gpu_dma\":%d}", tot_m, free_m, avail_m, anon_m, fcache_m, kern_m, zmem, zorig, gdma_m;
        }' /proc/meminfo)

        PROCS_JSON=$(ps -eo pid,ppid,uid,s,rss,args 2>/dev/null | "$BB" awk -v anr="${ANR_SHIELD:-false}" '
        NR>1 && $5 >= 2048 && $6 !~ /^\[/ {
            pid=$1+0; ppid=$2+0; uid=$3+0; st=$4; rss=int($5/1024);
            p0=$6;
            cmd=$6; for(i=7;i<=NF;i++) cmd=cmd" "$i;
            if (p0 == "sh" && cmd ~ /(api\.cgi|watcher\.sh)/) next;

            is_pkg = 0; base = p0; subn = "";
            if (index(p0, "/") == 0 && index(p0, ".") > 0) {
                is_pkg = 1;
                colon = index(p0, ":");
                if (colon > 0) {
                    base = substr(p0, 1, colon - 1);
                    subn = substr(p0, colon);
                }
            } else {
                n = split(p0, arr, "/");
                base = arr[n];
            }

            cat = "native";
            if (is_pkg == 1) {
                if (uid >= 10000 && base !~ /^(com\.android\.systemui|com\.android\.phone|com\.android\.providers|com\.transsion\.XOSLauncher|com\.google\.android\.apps\.nexuslauncher|com\.android\.launcher3|com\.transsion\.kolun\.aiservice|com\.transsion\.smartpanel|com\.transsion\.dynamicbar|com\.google\.android\.gms)$/) {
                    cat = "app";
                } else {
                    cat = "sys";
                }
            } else if (base ~ /^(system_server|surfaceflinger)$/) {
                cat = "sys";
            }

            prot = 0;
            if (pid <= 10 || base ~ /^(init|zygote|zygote64|webview_zygote|system_server|surfaceflinger|servicemanager|hwservicemanager|vndservicemanager|lmkd|vold|netd|logd|keystore2|installd|adbd|magiskd|magisk|ksud|apd|httpd|busybox)$/ || cmd ~ /(httpd|watcher\.sh|api\.cgi)/) {
                prot = 2;
            } else if (is_pkg == 1 && base ~ /^(com\.android\.systemui|com\.android\.phone|com\.android\.providers\.|com\.android\.permissioncontroller|com\.google\.android\.webview|com\.android\.webview)/) {
                prot = 2;
            } else if (anr == "true" && base == "com.transsion.kolun.aiservice") {
                prot = 2;
            } else if (is_pkg == 1 && base ~ /^(com\.transsion\.XOSLauncher|com\.google\.android\.apps\.nexuslauncher|com\.android\.launcher3|com\.android\.settings|com\.google\.android\.inputmethod\.latin|com\.google\.android\.gms|com\.android\.chrome|org\.mozilla\.firefox|com\.android\.shell)$/) {
                prot = 1;
            }

            gsub(/\\/, "\\\\", base); gsub(/"/, "\\\"", base);
            gsub(/\\/, "\\\\", subn); gsub(/"/, "\\\"", subn);
            printf "%07d|{\"pid\":%d,\"ppid\":%d,\"uid\":%d,\"st\":\"%s\",\"rss\":%d,\"base\":\"%s\",\"sub\":\"%s\",\"pkg\":%d,\"cat\":\"%s\",\"prot\":%d}\n", rss, pid, ppid, uid, st, rss, base, subn, is_pkg, cat, prot;
        }' | sort -t'|' -k1 -rn | head -n 75 | cut -d'|' -f2- | "$BB" awk '{printf "%s%s", (NR>1?",":""), $0}')
        [ -z "$PROCS_JSON" ] && PROCS_JSON=""

        DIS_JSON=$(pm list packages -d 2>/dev/null | sed 's/^package://' | head -n 80 | "$BB" awk '{gsub(/"/,""); printf "%s\"%s\"", (NR>1?",":""), $1}')
        printf '{"ok":true,"mem":%s,"procs":[%s],"disabled":[%s]}\n' "$MEM_JSON" "$PROCS_JSON" "$DIS_JSON"
        ;;

    proc_act)
        [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
        # Clean URL-decoded safe chars
        PKG_CLEAN=$(printf '%s' "$PKG_ARG" | tr -cd 'a-zA-Z0-9._-')
        PID_CLEAN=$(printf '%s' "$PID_ARG" | tr -cd '0-9')

        # Server-side critical protection check
        is_crit=0
        if [ -n "$PID_CLEAN" ] && [ "$PID_CLEAN" -le 10 ] 2>/dev/null; then is_crit=2; fi
        case "$PKG_CLEAN" in
            init|zygote|zygote64|webview_zygote|system_server|surfaceflinger|servicemanager|hwservicemanager|vndservicemanager|lmkd|vold|netd|logd|keystore2|installd|adbd|magiskd|magisk|ksud|apd|httpd|busybox) is_crit=2 ;;
            com.android.systemui|com.android.phone|com.android.permissioncontroller|com.google.android.webview|com.android.webview|com.android.providers.*) is_crit=2 ;;
            com.transsion.kolun.aiservice) [ "$ANR_SHIELD" = "true" ] && is_crit=2 ;;
            com.transsion.XOSLauncher|com.google.android.apps.nexuslauncher|com.android.launcher3|com.android.settings|com.google.android.inputmethod.latin|com.google.android.gms|com.android.chrome|org.mozilla.firefox|com.android.shell) is_crit=1 ;;
        esac

        # Never allow touching httpd / watcher.sh by PID
        if [ -n "$PID_CLEAN" ] && [ -r "/proc/$PID_CLEAN/cmdline" ]; then
            CLINE=$(tr '\0' ' ' < "/proc/$PID_CLEAN/cmdline" 2>/dev/null)
            echo "$CLINE" | grep -qE "httpd|watcher\.sh|api\.cgi|system_server|surfaceflinger|adbd|magisk|ksud|apd" && is_crit=2
        fi

        if [ "$is_crit" -eq 2 ] && [ "$OP" != "enable" ]; then
            printf '{"ok":false,"error":"Критический системный процесс защищён от вмешательства!"}\n'
            exit 0
        fi

        case "$OP" in
            pause|resume)
                SIG=$([ "$OP" = "pause" ] && echo "STOP" || echo "CONT")
                CNT=0
                if [ -n "$PKG_CLEAN" ] && echo "$PKG_CLEAN" | grep -q "\."; then
                    for p in $(ps -eo pid,args 2>/dev/null | "$BB" awk -v t="$PKG_CLEAN" '$2 == t || index($2, t":") == 1 {print $1}'); do
                        [ "$p" -gt 10 ] 2>/dev/null && kill -"$SIG" "$p" 2>/dev/null && CNT=$((CNT + 1))
                    done
                elif [ -n "$PID_CLEAN" ]; then
                    kill -"$SIG" "$PID_CLEAN" 2>/dev/null && CNT=1
                fi
                MSG=$([ "$OP" = "pause" ] && echo "Приостановлено процессов: $CNT (SIGSTOP)" || echo "Возобновлено процессов: $CNT (SIGCONT)")
                printf '{"ok":true,"count":%d,"message":"%s"}\n' "$CNT" "$MSG"
                ;;
            stop)
                if [ -n "$PKG_CLEAN" ] && echo "$PKG_CLEAN" | grep -q "\."; then
                    am force-stop "$PKG_CLEAN" >/dev/null 2>&1
                    printf '{"ok":true,"message":"Пакет %s выгружен из ОЗУ"}\n' "$PKG_CLEAN"
                elif [ -n "$PID_CLEAN" ]; then
                    kill -TERM "$PID_CLEAN" 2>/dev/null
                    sleep 0.2
                    kill -9 "$PID_CLEAN" 2>/dev/null
                    printf '{"ok":true,"message":"Процесс PID %s остановлен"}\n' "$PID_CLEAN"
                else
                    printf '{"ok":false,"error":"Не указан PID или пакет"}\n'
                fi
                ;;
            disable)
                if [ "$is_crit" -ge 1 ]; then
                    printf '{"ok":false,"error":"Системный компонент защищён от отключения!"}\n'
                    exit 0
                fi
                if [ -n "$PKG_CLEAN" ] && echo "$PKG_CLEAN" | grep -q "\."; then
                    pm disable-user --user 0 "$PKG_CLEAN" >/dev/null 2>&1
                    am force-stop "$PKG_CLEAN" >/dev/null 2>&1
                    printf '{"ok":true,"message":"Приложение %s отключено и выгружено"}\n' "$PKG_CLEAN"
                else
                    printf '{"ok":false,"error":"Можно отключать только Android-пакеты"}\n'
                fi
                ;;
            enable)
                if [ -n "$PKG_CLEAN" ] && echo "$PKG_CLEAN" | grep -q "\."; then
                    pm enable "$PKG_CLEAN" >/dev/null 2>&1
                    pm unsuspend "$PKG_CLEAN" >/dev/null 2>&1
                    printf '{"ok":true,"message":"Приложение %s снова включено"}\n' "$PKG_CLEAN"
                else
                    printf '{"ok":false,"error":"Некорректный пакет"}\n'
                fi
                ;;
            *)
                printf '{"ok":false,"error":"Unknown op"}\n'
                ;;
        esac
        ;;

    *)
        echo "{\"ok\":false,\"error\":\"unknown_action\"}"
        ;;
esac
