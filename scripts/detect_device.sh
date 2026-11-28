#!/system/bin/sh
# OptiX Omni • Dynamic Device, Brand, SoC, Root & Media Path Detector

find_busybox() {
    for _bb in \
        /data/adb/magisk/busybox \
        /data/adb/ksu/bin/busybox \
        /data/adb/ap/bin/busybox \
        /system/xbin/busybox \
        /system/bin/busybox; do
        if [ -x "$_bb" ]; then
            echo "$_bb"
            return 0
        fi
    done
    command -v busybox 2>/dev/null
}

BB_BIN=$(find_busybox)

DEV_BRAND=$(getprop ro.product.brand 2>/dev/null)
DEV_MFR=$(getprop ro.product.manufacturer 2>/dev/null)
DEV_MODEL=$(getprop ro.product.model 2>/dev/null)
DEV_HW=$(getprop ro.hardware 2>/dev/null)
DEV_BOARD=$(getprop ro.product.board 2>/dev/null)
DEV_PLATFORM=$(getprop ro.board.platform 2>/dev/null)
DEV_REL=$(getprop ro.build.version.release 2>/dev/null)
DEV_SDK=$(getprop ro.build.version.sdk 2>/dev/null)
DEV_SLOT=$(getprop ro.boot.slot_suffix 2>/dev/null)

_BL=$(printf '%s %s' "$DEV_BRAND" "$DEV_MFR" | tr 'A-Z' 'a-z')
_SL=$(printf '%s %s %s' "$DEV_HW" "$DEV_BOARD" "$DEV_PLATFORM" | tr 'A-Z' 'a-z')
_ML=$(printf '%s' "$DEV_MODEL" | tr 'A-Z' 'a-z')

ROOT_MGR="Magisk"
[ -d /data/adb/ksu ] && ROOT_MGR="KernelSU"
[ -d /data/adb/ap ] && ROOT_MGR="APatch"
[ -d /data/adb/magisk ] && [ "$ROOT_MGR" = "Magisk" ] && ROOT_MGR="Magisk"

HAS_GED=false
[ -d /sys/kernel/ged/hal ] && HAS_GED=true

# Auto-detect device platform profile
DEVICE_MODE="generic_aosp"
case "$_BL" in
    *infinix*|*tecno*|*itel*|*transsion*)
        case "$_SL" in
            *mt*|*helio*|*dimensity*) DEVICE_MODE="transsion_mtk" ;;
            *) [ "$HAS_GED" = "true" ] && DEVICE_MODE="transsion_mtk" ;;
        esac
        ;;
    *google*)
        DEVICE_MODE="pixel_tensor"
        ;;
esac

# Secondary Tensor SoC / Pixel fallback check
if [ "$DEVICE_MODE" = "generic_aosp" ]; then
    case "$_ML $_SL" in
        *pixel*|*gs101*|*gs201*|*zuma*|*zumapro*|*laguna*|*slider*|*cloudripper*|*pantah*|*felix*|*lynx*|*shusky*|*akita*|*caiman*|*komodo*|*tokay*|*frankel*)
            DEVICE_MODE="pixel_tensor"
            ;;
    esac
fi

# Detect GPU devfreq path dynamically (Mali on Tensor / generic GPU)
GPU_DEVFREQ=""
for _gd in \
    /sys/devices/platform/*.mali/devfreq/* \
    /sys/class/devfreq/*mali* \
    /sys/class/devfreq/*gpu* \
    /sys/class/devfreq/*g3d*; do
    if [ -d "$_gd" ] && [ -e "$_gd/cur_freq" ]; then
        GPU_DEVFREQ="$_gd"
        break
    fi
done

# Detect MTK Boot Logo partition availability (ONLY on Transsion/MTK)
HAS_MTK_LOGO=false
LOGO_BLK=""
if [ "$DEVICE_MODE" = "transsion_mtk" ]; then
    if [ -n "$DEV_SLOT" ] && [ -e "/dev/block/by-name/logo${DEV_SLOT}" ]; then
        LOGO_BLK="/dev/block/by-name/logo${DEV_SLOT}"
    elif [ -e /dev/block/by-name/logo_a ]; then
        LOGO_BLK="/dev/block/by-name/logo_a"
    elif [ -e /dev/block/by-name/logo ]; then
        LOGO_BLK="/dev/block/by-name/logo"
    fi
    [ -n "$LOGO_BLK" ] && HAS_MTK_LOGO=true
fi

# Detect real bootanimation.zip / shutdownanimation.zip paths
BOOTANIM_PATH=""
for _bp in /product/media/bootanimation.zip /system/media/bootanimation.zip /oem/media/bootanimation.zip; do
    if [ -f "$_bp" ]; then
        BOOTANIM_PATH="$_bp"
        break
    fi
done
[ -z "$BOOTANIM_PATH" ] && BOOTANIM_PATH="/product/media/bootanimation.zip"

BOOTANIM_DARK_PATH=""
for _bdp in /product/media/bootanimation-dark.zip /system/media/bootanimation-dark.zip; do
    if [ -f "$_bdp" ]; then
        BOOTANIM_DARK_PATH="$_bdp"
        break
    fi
done

SHUTDOWN_PATH=""
for _sp in /product/media/shutdownanimation.zip /system/media/shutdownanimation.zip /oem/media/shutdownanimation.zip; do
    if [ -f "$_sp" ]; then
        SHUTDOWN_PATH="$_sp"
        break
    fi
done

# Screen resolution (cached cleanly to keep CGI fast)
SCREEN_W=1080
SCREEN_H=2400
_SCR_CACHE="/data/adb/optix/screen_size"
if [ -s "$_SCR_CACHE" ]; then
    read -r SCREEN_W SCREEN_H < "$_SCR_CACHE" 2>/dev/null
else
    _WMS=$(wm size 2>/dev/null | grep -m1 "Physical size:" | sed 's/.*Physical size:[[:space:]]*//')
    if [ -n "$_WMS" ]; then
        _W="${_WMS%%x*}"
        _H="${_WMS##*x}"
        case "$_W" in ''|*[!0-9]*) ;; *) SCREEN_W="$_W" ;; esac
        case "$_H" in ''|*[!0-9]*) ;; *) SCREEN_H="$_H" ;; esac
        [ -d /data/adb/optix ] && echo "$SCREEN_W $SCREEN_H" > "$_SCR_CACHE" 2>/dev/null
    fi
fi
