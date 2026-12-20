#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

mode="${ANDROID_MODE:-auto}"
if [[ "$mode" == auto ]]; then
    if [[ -n "${ADB_SERVER_SOCKET:-}" ]]; then
        mode=remote
    else
        mode=emulator
    fi
fi
log_info "Starting mode=$mode on $(uname -m)."
case "$mode" in
    emulator) exec ./start_emu_headless.sh --appium ;;
    remote)
        : "${ADB_SERVER_SOCKET:=tcp:host.docker.internal:5037}"
        export ADB_SERVER_SOCKET
        exec ./start_appium.sh ;;
    appium) exec ./start_appium.sh ;;
    *) abort_with_error "ANDROID_MODE must be auto, emulator, remote or appium." ;;
esac
