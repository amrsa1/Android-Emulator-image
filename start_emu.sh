#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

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
args=(-avd "$name" -port "$port" -no-metrics -no-snapshot -no-boot-anim -no-audio -camera-back none)
if is_arm64_arch; then
    # Use the built-in modem. The external simulator needs IPv6 even on
    # loopback and leaves Android's radio service spinning on isolated networks.
    args+=(-feature "-Vulkan,-ModemSimulator,-Uwb")
fi
for option in "$@"; do
    case "$option" in
        --headless) mode=headless; args+=(-no-window -memory 2048) ;;
        --appium) with_appium=true ;;
        *) abort_with_error "Unknown emulator option: $option" ;;
    esac
done
if [[ "$mode" == headed && -z "${DISPLAY:-}" ]]; then
    abort_with_error "A display is required. Start ./start_vnc.sh or use ./start_emu.sh --headless."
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
if [[ "$mode" == headed && "${ANDROID_MODE:-}" == vnc ]]; then
    # Keep the Android window and the interactive terminal side by side.
    for _ in {1..10}; do
        if wmctrl -r "Android Emulator -" -e 0,68,60,-1,-1; then break; fi
        kill -0 "$emu_pid" 2>/dev/null || break
        sleep 1
    done
fi
wait_for_boot "$serial" "$emu_pid" "$logfile"
if is_arm64_arch; then
    log_info "Waiting for the Android home screen."
    timeout 15 adb -s "$serial" shell wm dismiss-keyguard >/dev/null 2>&1 || true
    start=$SECONDS
    until timeout 15 adb -s "$serial" shell dumpsys window 2>/dev/null |
        grep -E 'mCurrentFocus=.*com[.]android[.]launcher3/' >/dev/null; do
        kill -0 "$emu_pid" 2>/dev/null || abort_with_error "Emulator exited before the home screen."
        (( SECONDS - start < 180 )) || abort_with_error "Android booted but Launcher3 did not gain focus. Check adb logcat."
        sleep 3
    done
    log_success "Android home screen is in focus."
else
    adb -s "$serial" shell input keyevent 82 >/dev/null 2>&1 || true
fi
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
