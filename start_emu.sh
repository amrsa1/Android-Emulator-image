#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

if is_arm64_arch; then
    abort_with_error "The Linux emulator needs x86-64. On Apple silicon, run ./macos.sh on macOS."
fi
[[ -z "${ADB_SERVER_SOCKET:-}" ]] || abort_with_error "Unset ADB_SERVER_SOCKET to start a local emulator."
require_command emulator
require_command adb

name="${EMULATOR_NAME:-nexus}"
port="${EMULATOR_PORT:-5554}"
validate_console_port "$port"
serial="emulator-$port"
export ANDROID_SERIAL="$serial"
runtime="${TMPDIR:-/tmp}"
logfile="$runtime/android-emulator.log"
mode=headed
with_appium=false
args=(-avd "$name" -port "$port" -no-snapshot -no-boot-anim -no-audio -camera-back none)
for option in "$@"; do
    case "$option" in
        --headless) mode=headless; args+=(-no-window -memory 2048) ;;
        --appium) with_appium=true ;;
        *) abort_with_error "Unknown emulator option: $option" ;;
    esac
done
if [[ "$mode" == headed && -z "${DISPLAY:-}" ]]; then
    abort_with_error "A display is required. Start ./start_vnc.sh or use ./start_emu_headless.sh."
fi
case "${HW_ACCEL_OVERRIDE:--accel on}" in
    '-accel on'|on)
        [[ -r /dev/kvm && -w /dev/kvm ]] ||
            abort_with_error "No access to /dev/kvm. Use the Linux KVM Compose override and set KVM_GID. For macOS, use ./macos.sh."
        accel=on ;;
    '-accel off'|off)
        accel=off
        log_warn "CPU emulation may be too slow to boot before the timeout." ;;
    *) abort_with_error "HW_ACCEL_OVERRIDE must be '-accel on' or '-accel off'." ;;
esac
if adb -s "$serial" get-state >/dev/null 2>&1; then
    abort_with_error "$serial is already connected. Choose another EMULATOR_PORT."
fi

emu_pid=''
appium_pid=''
cleanup() {
    stop_child "$appium_pid"
    stop_child "$emu_pid"
    rm -f "$runtime/android.serial"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

gpu="${GPU_MODE:-software}"
log_info "Launching $name ($serial, $mode, accel=$accel, gpu=$gpu). Log: $logfile"
emulator "${args[@]}" -gpu "$gpu" -accel "$accel" >"$logfile" 2>&1 &
emu_pid=$!
wait_for_boot "$serial" "$emu_pid" "$logfile"
adb -s "$serial" shell input keyevent 82 >/dev/null 2>&1 || true
for setting in window_animation_scale transition_animation_scale animator_duration_scale; do
    adb -s "$serial" shell settings put global "$setting" 0 ||
        log_warn "Could not disable $setting."
done
if "$with_appium"; then
    ./start_appium.sh &
    appium_pid=$!
    wait -n "$emu_pid" "$appium_pid"
else
    printf '%s\n' "$serial" > "$runtime/android.serial"
    wait "$emu_pid"
fi
