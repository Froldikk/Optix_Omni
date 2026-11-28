#!/system/bin/sh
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
. "$MODDIR/scripts/detect_device.sh"

printf "Content-Type: application/json; charset=utf-8\r\n"
printf "Cache-Control: no-store, no-cache\r\n"
printf "Access-Control-Allow-Origin: *\r\n\r\n"

BB="$BB_BIN"
[ -z "$BB" ] && BB=$(command -v busybox 2>/dev/null)

TARGET=""
OLD_IFS="$IFS"
IFS='&'
for pair in $QUERY_STRING; do
    k="${pair%%=*}"
    v="${pair#*=}"
    [ "$k" = "target" ] && TARGET="$v"
done
IFS="$OLD_IFS"

if [ "$REQUEST_METHOD" != "POST" ]; then
    printf '{"ok":false,"error":"POST method required"}\n'
    exit 0
fi

case "$CONTENT_LENGTH" in
    ''|*[!0-9]*)
        printf '{"ok":false,"error":"Invalid Content-Length"}\n'
        exit 0
        ;;
esac

if [ "$CONTENT_LENGTH" -le 0 ] || [ "$CONTENT_LENGTH" -gt 67108864 ]; then
    printf '{"ok":false,"error":"Payload size out of range (1B..64MB)"}\n'
    exit 0
fi

TMP_UP="/data/local/tmp/optix_upload_$$.bin"
"$BB" dd of="$TMP_UP" bs=65536 iflag=count_bytes,fullblock count="$CONTENT_LENGTH" 2>/dev/null
RECV=$(wc -c < "$TMP_UP" 2>/dev/null | tr -d ' \n\r')

if [ "$RECV" != "$CONTENT_LENGTH" ]; then
    rm -f "$TMP_UP"
    printf '{"ok":false,"error":"Incomplete upload (%s/%s bytes)"}\n' "$RECV" "$CONTENT_LENGTH"
    exit 0
fi

OUT=""
RC=1
case "$TARGET" in
    bootlogo)
        OUT=$(sh "$MODDIR/scripts/logo_tool.sh" apply "$TMP_UP" 2>&1)
        RC=$?
        ;;
    bootanim)
        OUT=$(sh "$MODDIR/scripts/bootanim_tool.sh" install "$TMP_UP" 2>&1)
        RC=$?
        ;;
    shutdown)
        OUT=$(sh "$MODDIR/scripts/bootanim_tool.sh" install_shutdown "$TMP_UP" 2>&1)
        RC=$?
        ;;
    *)
        OUT="ERROR: Unknown target '$TARGET'"
        RC=1
        ;;
esac

rm -f "$TMP_UP"
CLEAN_OUT=$(printf '%s' "$OUT" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n\r' '  ')

if [ "$RC" -eq 0 ]; then
    printf '{"ok":true,"target":"%s","bytes":%s,"message":"%s"}\n' "$TARGET" "$RECV" "$CLEAN_OUT"
else
    printf '{"ok":false,"target":"%s","error":"%s"}\n' "$TARGET" "$CLEAN_OUT"
fi
