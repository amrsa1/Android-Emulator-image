#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

require_command appium
port="${APPIUM_PORT:-4723}"
if [[ "$port" == null ]]; then port=4723; fi
is_valid_port "$port" || abort_with_error "APPIUM_PORT must be an integer from 1 to 65535."
args=(server --address 0.0.0.0 --port "$port" --log-level "${APPIUM_LOG_LEVEL:-warn}" --log-timestamp)
if [[ ! -t 1 || -n "${NO_COLOR:-}" ]]; then args+=(--log-no-colors); fi

if [[ -n "${ADB_SERVER_SOCKET:-}" ]]; then
    [[ "$ADB_SERVER_SOCKET" =~ ^tcp:([a-zA-Z0-9._-]+):([0-9]+)$ ]] ||
        abort_with_error "Use ADB_SERVER_SOCKET=tcp:HOST:PORT for remote ADB."
    host="${BASH_REMATCH[1]}"
    adb_port="${BASH_REMATCH[2]}"
    is_valid_port "$adb_port" || abort_with_error "Invalid ADB server port."
    validate_serial "${ANDROID_SERIAL:-}"
    require_command adb
    log_info "Connecting to ADB at $host:$adb_port for $ANDROID_SERIAL."
    timeout 6 adb devices >/dev/null ||
        abort_with_error "ADB is unreachable. Run 'adb start-server' on the host and check Docker networking."
    wait_for_boot "$ANDROID_SERIAL"
    # UiAutomator2 10.8.8 still reads remoteAdbHost for the session proxy.
    # adbHost alone reaches ADB but leaves the proxy on container loopback.
    defaults=$(printf '{"appium:remoteAdbHost":"%s","appium:adbPort":%s,"appium:udid":"%s","appium:suppressKillServer":true}' \
        "$host" "$adb_port" "$ANDROID_SERIAL")
    args+=(--default-capabilities "$defaults")
fi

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
