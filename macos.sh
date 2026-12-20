#!/usr/bin/env bash
# Run with the Bash shipped in macOS. No host npm, Java or Appium required.
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

usage() {
    cat <<'HELP'
Usage: ./macos.sh --list
       ./macos.sh [--headless] AVD_NAME
       ./macos.sh --attach SERIAL

Launch a disposable Android emulator or use a connected device.
Appium runs in Docker. Ctrl-C ends this run and leaves attached devices alone.
HELP
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    '') usage; exit 2 ;;
esac
[[ $(uname -s) == Darwin ]] || abort_with_error "Run ./macos.sh on macOS, outside Docker."
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
export PATH="$sdk/emulator:$sdk/platform-tools:$PATH"
headless=false
attach=false
case "$1" in
    --list) require_command emulator; exec emulator -list-avds ;;
    --attach) attach=true; shift ;;
    --headless) headless=true; shift ;;
esac
[[ $# == 1 ]] || { usage; exit 2; }
require_command adb
require_command docker
port="${APPIUM_PORT:-4723}"
is_valid_port "$port" || abort_with_error "APPIUM_PORT must be from 1 to 65535."
[[ -z "${ADB_SERVER_SOCKET:-}" ]] || abort_with_error "Unset ADB_SERVER_SOCKET to use the Mac's local ADB server."
docker info >/dev/null 2>&1 || abort_with_error "Start Docker Desktop and try again."
adb start-server
if "$attach"; then
    serial="$1"
    validate_serial "$serial"
    [[ $(adb -s "$serial" get-state 2>/dev/null || true) == device ]] ||
        abort_with_error "Device $serial is unavailable. Check 'adb devices -l' and authorize USB debugging."
else
    require_command emulator
    avd="$1"
    emulator -list-avds | grep -Fx -- "$avd" >/dev/null ||
        abort_with_error "Unknown AVD '$avd'. Run ./macos.sh --list or create an ARM64 device in Android Studio."
    console="${EMULATOR_PORT:-5554}"
    validate_console_port "$console"
    serial="emulator-$console"
    if nc -z 127.0.0.1 "$console" || nc -z 127.0.0.1 "$((console + 1))"; then
        abort_with_error "Emulator ports are busy. Use --attach $serial or set EMULATOR_PORT to another even port."
    fi
fi

# Run one container by ID so unrelated Compose projects cannot stop this session.
log_info "Building the Appium image for Docker Desktop."
image=$(docker build --quiet -t android-emulator:macos .)
run_dir=$(mktemp -d "${TMPDIR:-/tmp}/android-emulator.XXXXXXXX")
emu_pid=''
container_pid=''
cleanup() {
    if [[ -s "$run_dir/cid" ]]; then
        docker stop --time 10 "$(cat "$run_dir/cid")" >/dev/null 2>&1 || true
    fi
    stop_child "$container_pid"
    if [[ -n "$emu_pid" ]]; then
        log_info "Stopping the emulator launched by this run."
        stop_child "$emu_pid"
    fi
    rm -f "$run_dir/cid"
    rmdir "$run_dir" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if ! "$attach"; then
    logfile="$run_dir/emulator.log"
    args=(-avd "$avd" -port "$console" -read-only -no-snapshot -no-boot-anim)
    if "$headless"; then args+=(-no-window -no-audio); fi
    log_info "Starting $avd on macOS as $serial. Emulator log: $logfile"
    emulator "${args[@]}" >"$logfile" 2>&1 &
    emu_pid=$!
fi
log_info "Appium will be available at http://127.0.0.1:$port after $serial boots. Press Ctrl-C to stop."
# Keep ADB on the Mac's loopback interface. Only Appium is published to the host.
docker run --rm --init --cidfile "$run_dir/cid" \
    -p "127.0.0.1:$port:$port" \
    -e ANDROID_MODE=remote -e ANDROID_SERIAL="$serial" \
    -e ADB_SERVER_SOCKET=tcp:host.docker.internal:5037 \
    -e APPIUM_PORT="$port" -e APPIUM_LOG_LEVEL="${APPIUM_LOG_LEVEL:-warn}" \
    -e EMULATOR_TIMEOUT="${EMULATOR_TIMEOUT:-300}" \
    --health-start-period="${EMULATOR_TIMEOUT:-300}s" "$image" &
container_pid=$!
if [[ -n "$emu_pid" ]]; then
    while kill -0 "$container_pid" 2>/dev/null; do
        if ! kill -0 "$emu_pid" 2>/dev/null; then
            tail -n 15 "$logfile" >&2
            abort_with_error "$avd exited. Check $logfile."
        fi
        sleep 2
    done
fi
wait "$container_pid"
