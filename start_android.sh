#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

mode="${ANDROID_MODE:-emulator}"
log_info "Starting mode=$mode on $(uname -m)."
case "$mode" in
    emulator) exec ./start_emu.sh --headless --appium ;;
    vnc) exec ./start_vnc.sh ;;
    appium) exec ./start_appium.sh ;;
    *) abort_with_error "ANDROID_MODE must be emulator, vnc or appium." ;;
esac
