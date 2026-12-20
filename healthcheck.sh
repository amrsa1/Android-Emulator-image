#!/usr/bin/env bash
set -euo pipefail
# Check only the services requested. Never create a WebDriver session here.
cd "${TMPDIR:-/tmp}"
checked=0
# A listening VNC socket alone cannot tell us whether Android is usable.
if [[ "${ANDROID_MODE:-}" == vnc ]]; then
    [[ -s vnc.port && -s android.serial && -s appium.port ]]
fi
if [[ -s appium.port ]]; then
    curl -fsS --max-time 2 "http://127.0.0.1:$(cat appium.port)/status" |
        grep -Eq '"ready"[[:space:]]*:[[:space:]]*true'
    checked=1
fi
if [[ -s android.serial ]]; then
    timeout 12 adb -s "$(cat android.serial)" shell getprop sys.boot_completed |
        grep -Eq '^1[[:space:]]*$'
    checked=1
fi
if [[ -s vnc.port ]]; then
    timeout 2 bash -c 'exec 3<>/dev/tcp/127.0.0.1/5900'
    checked=1
fi
[[ "$checked" == 1 ]]
