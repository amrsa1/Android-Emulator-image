#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

[[ -n "${VNC_PASSWORD:-}" ]] || abort_with_error "Set VNC_PASSWORD before starting the desktop."
for program in Xvfb xdpyinfo fluxbox wmctrl x11vnc xterm; do require_command "$program"; done
export DISPLAY="${XVFB_DISPLAY:-:1}"
limit="${XVFB_TIMEOUT:-10}"
[[ "$limit" =~ ^[1-9][0-9]{0,3}$ ]] || abort_with_error "XVFB_TIMEOUT must be a positive number of seconds."
x_pid='' wm_pid='' vnc_pid='' term_pid=''
password_file=$(mktemp)
cleanup() {
    stop_child "$vnc_pid"
    stop_child "$term_pid"
    stop_child "$wm_pid"
    stop_child "$x_pid"
    rm -f "$password_file" /tmp/vnc.port
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# x11vnc reads this once and unlinks it. Keep the password out of process arguments.
printf '%s\n' "$VNC_PASSWORD" >"$password_file"
unset VNC_PASSWORD
wait_until() {
    local pid="$1" service="$2" started=$SECONDS
    shift 2
    until "$@" >/dev/null 2>&1; do
        kill -0 "$pid" 2>/dev/null || abort_with_error "$service exited during startup. Check /tmp/$service.log."
        (( SECONDS - started < limit )) || abort_with_error "$service took longer than ${limit}s. Check /tmp/$service.log."
        sleep 1
    done
}

log_info "Starting a password-protected Fluxbox desktop on $DISPLAY."
Xvfb "$DISPLAY" -nolisten tcp -screen "${XVFB_SCREEN:-0}" "${XVFB_RESOLUTION:-1280x1024x24}" >/tmp/xvfb.log 2>&1 &
x_pid=$!
wait_until "$x_pid" xvfb xdpyinfo -display "$DISPLAY"
fluxbox >/tmp/fluxbox.log 2>&1 &
wm_pid=$!
wait_until "$wm_pid" fluxbox wmctrl -m
xterm -e /bin/bash &
term_pid=$!
x11vnc -display "$DISPLAY" -rfbport 5900 -forever -shared -passwdfile "rm:$password_file" >/tmp/x11vnc.log 2>&1 &
vnc_pid=$!
wait_until "$vnc_pid" x11vnc bash -c 'exec 3<>/dev/tcp/127.0.0.1/5900'
printf '5900\n' > /tmp/vnc.port
log_success "VNC is listening on port 5900."
if is_arm64_arch; then
    log_info "ARM64 desktop only. Launch the Android window on your Mac with ./macos.sh."
else
    log_info "Run ./start_emu.sh in the desktop terminal to open the emulator."
fi
wait -n "$vnc_pid" "$wm_pid" "$x_pid"
