#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

[[ -n "${VNC_PASSWORD:-}" ]] || abort_with_error "Set VNC_PASSWORD before starting the desktop."
[[ "$VNC_PASSWORD" != *$'\n'* && "$VNC_PASSWORD" != *$'\r'* && "$VNC_PASSWORD" != __EMPTY__ ]] ||
    abort_with_error "Use a single-line nonempty VNC password."
for program in Xvfb xdpyinfo fluxbox wmctrl x11vnc xterm fbsetroot fbsetbg; do require_command "$program"; done
export DISPLAY="${XVFB_DISPLAY:-:1}"
limit="${XVFB_TIMEOUT:-10}"
[[ "$limit" =~ ^[1-9][0-9]{0,3}$ ]] || abort_with_error "XVFB_TIMEOUT must be a positive number of seconds."
x_pid='' wm_pid='' vnc_pid='' term_pid='' emu_pid=''
password_file=$(mktemp)
cleanup() {
    stop_child "$emu_pid"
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
Xvfb "$DISPLAY" -nolisten tcp -screen "${XVFB_SCREEN:-0}" "${XVFB_RESOLUTION:-1280x820x24}" >/tmp/xvfb.log 2>&1 &
x_pid=$!
wait_until "$x_pid" xvfb xdpyinfo -display "$DISPLAY"
# Avoid the distribution wallpaper prompt on a minimal Linux image.
mkdir -p "$HOME/.fluxbox"
cat > "$HOME/.fluxbox/init" <<'INIT'
session.configVersion: 13
session.menuFile: ~/.fluxbox/menu
session.keyFile: /etc/X11/fluxbox/keys
session.styleFile: ~/.fluxbox/android.style
session.screen0.toolbar.widthPercent: 100
session.screen0.toolbar.tools: iconbar, clock
session.screen0.toolbar.height: 25
session.screen0.strftimeFormat: %H:%M UTC
session.screen0.toolbar.placement: BottomCenter
session.screen0.focusModel: ClickFocus
session.screen0.rootCommand: fbsetroot -gradient diagonal -from "#0B1935" -to "#146273"
INIT
cat > "$HOME/.fluxbox/android.style" <<'STYLE'
background: none
*font: DejaVu Sans-9
*borderWidth: 1
*borderColor: #243951
window.button.focus: flat solid
window.button.focus.color: #263C54
window.button.unfocus: flat solid
window.button.unfocus.color: #20344C
window.button.focus.picColor: #C6E5F4
window.button.unfocus.picColor: #ADC7DF
window.button.pressed: flat solid
window.button.pressed.color: #148083
window.justify: center
menu.title: flat solid
menu.title.color: #213B54
menu.title.textColor: #B9DAF4
menu.frame: flat solid
menu.frame.color: #132337
menu.frame.textColor: #F7FAFF
menu.hilite: flat solid
menu.hilite.color: #23536C
menu.hilite.textColor: #FFFFFF
window.title.height: 27
window.title.focus: flat solid
window.title.focus.color: #263C54
window.title.unfocus: flat solid
window.title.unfocus.color: #20344C
window.label.focus: parentrelative
window.label.unfocus: parentrelative
window.label.focus.textColor: #FFFFFF
window.label.unfocus.textColor: #DBEAFE
window.borderColor: #29455C
window.handleWidth: 0
toolbar: flat solid
toolbar.color: #0B1528
toolbar.clock: parentrelative
toolbar.clock.textColor: #CAD9E7
toolbar.iconbar.focused: flat solid
toolbar.iconbar.focused.color: #1F4358
toolbar.iconbar.unfocused: flat solid
toolbar.iconbar.unfocused.color: #102338
toolbar.iconbar.focused.textColor: #FFFFFF
toolbar.iconbar.unfocused.textColor: #C0D4DF
STYLE
cat > "$HOME/.fluxbox/menu" <<'MENU'
[begin] (Android)
  [exec] (Terminal) {xterm -fa "DejaVu Sans Mono" -fs 12 -bg "#091423" -fg "#DFE9F4"}
  [reconfig] (Reload desktop)
[end]
MENU
# Fluxbox restores this entry at startup, including on an empty HOME.
fbsetbg -b -gradient diagonal -from '#0B1935' -to '#146273'
fluxbox >/tmp/fluxbox.log 2>&1 &
wm_pid=$!
wait_until "$wm_pid" fluxbox wmctrl -m
fbsetroot -gradient diagonal -from '#0B1935' -to '#146273'
xterm -title "Android Console" -fa 'DejaVu Sans Mono' -fs 12 -geometry 65x18-52+180 \
    -b 22 -bg '#091423' -fg '#DFE9F4' -cr '#5AF3B9' -e /start_console.sh &
term_pid=$!
x11vnc -desktop "Android Emulator" -display "$DISPLAY" -rfbport 5900 -forever -shared -passwdfile "rm:$password_file" >/tmp/x11vnc.log 2>&1 &
vnc_pid=$!
wait_until "$vnc_pid" x11vnc bash -c 'exec 3<>/dev/tcp/127.0.0.1/5900'
printf '5900\n' > /tmp/vnc.port
log_success "VNC is listening on port 5900."
if [[ "${ANDROID_MODE:-}" == vnc ]]; then
    ./start_emu.sh --appium &
    emu_pid=$!
    wait -n "$emu_pid" "$vnc_pid" "$wm_pid" "$x_pid"
else
    log_info "Run ./start_emu.sh in the desktop terminal to open the emulator with KVM."
    wait -n "$vnc_pid" "$wm_pid" "$x_pid"
fi
