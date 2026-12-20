#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

require_command appium
port="${APPIUM_PORT:-4723}"
is_valid_port "$port" || abort_with_error "APPIUM_PORT must be an integer from 1 to 65535."
args=(server --address 0.0.0.0 --port "$port" --log-level "${APPIUM_LOG_LEVEL:-warn}" --log-timestamp)
if [[ ! -t 1 || -n "${NO_COLOR:-}" ]]; then args+=(--log-no-colors); fi

[[ -z "${ADB_SERVER_SOCKET:-}" ]] || abort_with_error "Unset ADB_SERVER_SOCKET to use the container's ADB server."
runtime="${TMPDIR:-/tmp}"
appium_pid=''
cleanup() {
    stop_child "$appium_pid"
    rm -f "$runtime/appium.port"
    if [[ -n "${ANDROID_SERIAL:-}" ]]; then rm -f "$runtime/android.serial"; fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

log_info "Starting Appium on port $port."
appium "${args[@]}" &
appium_pid=$!
start=$SECONDS
until curl -fsS --max-time 2 "http://127.0.0.1:$port/status" 2>/dev/null | grep -Eq '"ready"[[:space:]]*:[[:space:]]*true'; do
    kill -0 "$appium_pid" 2>/dev/null || abort_with_error "Appium exited during startup. Check the preceding log."
    (( SECONDS - start < 45 )) || abort_with_error "Appium did not answer /status within 45s."
    sleep 1
done
if [[ -n "${ANDROID_SERIAL:-}" ]]; then
    printf '%s\n' "$ANDROID_SERIAL" > "$runtime/android.serial"
fi
printf '%s\n' "$port" > "$runtime/appium.port"
log_success "Appium is ready on port $port. GET /status"
wait "$appium_pid"
