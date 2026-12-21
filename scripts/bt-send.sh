#!/usr/bin/env bash
# Send a file over Bluetooth OBEX Object Push (OPP) using busctl --user.
# Emits newline-delimited JSON status updates to stdout.

set -u

ADDR="${1:-}"
FILE="${2:-}"

json_esc() {
    python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

LOG_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/flui/bt-transfer.log"
mkdir -p "$(dirname -- "$LOG_FILE")" 2>/dev/null || true

log_err() {
    printf '[%s] bt-send ERROR addr=%s file=%s: %s\n' \
        "$(date -Iseconds)" "$ADDR" "$FILE" "$1" >> "$LOG_FILE" 2>/dev/null || true
    printf 'bt-send ERROR: %s\n' "$1" >&2
}

emit() {
    local state="$1"
    local transferred="${2:-0}"
    local size="${3:-0}"
    local pct="${4:-0}"
    local err="${5:-}"
    local fname
    fname="$(basename -- "$FILE")"
    if [ "$state" = "error" ] && [ -n "$err" ]; then
        log_err "$err"
    fi
    printf '{"state":%s,"transferred":%s,"size":%s,"percent":%s,"file":%s,"error":%s}\n' \
        "$(json_esc "$state")" \
        "$transferred" \
        "$size" \
        "$pct" \
        "$(json_esc "$fname")" \
        "$(json_esc "$err")"
}

if [ -z "$ADDR" ] || [ -z "$FILE" ]; then
    emit "error" 0 0 0 "Missing device address or file path"
    exit 1
fi

if [ ! -f "$FILE" ] || [ ! -r "$FILE" ]; then
    emit "error" 0 0 0 "File not found or unreadable"
    exit 1
fi

FILE="$(realpath -- "$FILE")"
FILE_SIZE="$(stat -c%s -- "$FILE" 2>/dev/null || echo 0)"
SESSION=""

cleanup() {
    if [ -n "$SESSION" ]; then
        busctl --user call org.bluez.obex /org/bluez/obex org.bluez.obex.Client1 RemoveSession o "$SESSION" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

emit "connecting" 0 "$FILE_SIZE" 0 ""

# Ensure obexd is reachable on the user session bus
busctl --user call org.bluez.obex /org/bluez/obex org.freedesktop.DBus.Peer Ping >/dev/null 2>&1 || true

SESSION_OUT="$(busctl --user call org.bluez.obex /org/bluez/obex org.bluez.obex.Client1 CreateSession 'sa{sv}' "$ADDR" 1 Target s opp 2>&1)"
SESSION_RC=$?
if [ "$SESSION_RC" -ne 0 ]; then
    emit "error" 0 "$FILE_SIZE" 0 "Could not connect to device (make sure it supports file transfer and is paired/reachable)"
    exit 1
fi

SESSION="$(printf '%s\n' "$SESSION_OUT" | sed -n 's/^o "\([^"]*\)".*/\1/p')"
if [ -z "$SESSION" ]; then
    emit "error" 0 "$FILE_SIZE" 0 "Invalid OBEX session response"
    exit 1
fi

SEND_OUT="$(busctl --user call org.bluez.obex "$SESSION" org.bluez.obex.ObjectPush1 SendFile s "$FILE" 2>&1)"
SEND_RC=$?
if [ "$SEND_RC" -ne 0 ]; then
    emit "error" 0 "$FILE_SIZE" 0 "Failed to start transfer"
    exit 1
fi

TRANSFER="$(printf '%s\n' "$SEND_OUT" | sed -n 's/^o "\([^"]*\)".*/\1/p')"
if [ -z "$TRANSFER" ]; then
    emit "error" 0 "$FILE_SIZE" 0 "Invalid transfer response"
    exit 1
fi

emit "queued" 0 "$FILE_SIZE" 0 ""

while true; do
    STATUS_OUT="$(busctl --user get-property org.bluez.obex "$TRANSFER" org.bluez.obex.Transfer1 Status 2>/dev/null)" || break
    STATUS="$(printf '%s\n' "$STATUS_OUT" | sed -n 's/^s "\([^"]*\)".*/\1/p')"

    TRANS_OUT="$(busctl --user get-property org.bluez.obex "$TRANSFER" org.bluez.obex.Transfer1 Transferred 2>/dev/null || true)"
    TRANSFERRED="$(printf '%s\n' "$TRANS_OUT" | awk '{print $2}')"
    [[ "$TRANSFERRED" =~ ^[0-9]+$ ]] || TRANSFERRED=0

    SIZE_OUT="$(busctl --user get-property org.bluez.obex "$TRANSFER" org.bluez.obex.Transfer1 Size 2>/dev/null || true)"
    SIZE="$(printf '%s\n' "$SIZE_OUT" | awk '{print $2}')"
    [[ "$SIZE" =~ ^[0-9]+$ ]] || SIZE="$FILE_SIZE"

    PCT=0
    if [ "$SIZE" -gt 0 ]; then
        PCT=$(( TRANSFERRED * 100 / SIZE ))
        [ "$PCT" -gt 100 ] && PCT=100
    fi

    case "$STATUS" in
        complete)
            emit "complete" "$SIZE" "$SIZE" 100 ""
            exit 0
            ;;
        error)
            emit "error" "$TRANSFERRED" "$SIZE" "$PCT" "Transfer rejected or interrupted"
            exit 1
            ;;
        queued|active|suspended)
            emit "$STATUS" "$TRANSFERRED" "$SIZE" "$PCT" ""
            ;;
        "")
            break
            ;;
    esac

    sleep 0.3
done

emit "error" 0 "$FILE_SIZE" 0 "Transfer ended unexpectedly"
exit 1
