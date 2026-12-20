#!/usr/bin/env bash
# The VNC terminal runs as the image user. Display actual on-device values.
set -u
export PS1='\[\e[1;38;5;85m\]$\[\e[0m\] '
if [[ "${ANDROID_MODE:-}" == vnc ]]; then
    printf 'Waiting for the emulator and Appium...\n'
    until [[ -s /tmp/appium.port && -s /tmp/android.serial ]]; do sleep 1; done
    printf '\033[H\033[2J'
    printf '\033[1;38;5;85mAndroid %s\033[0m   /   API %s   /   %s\n' \
        "$(adb shell getprop ro.build.version.release)" \
        "$(adb shell getprop ro.build.version.sdk)" \
        "$(adb shell getprop ro.product.cpu.abi)"
    printf '\033[38;5;117mAppium\033[0m       http://127.0.0.1:%s\n\n' "$(cat /tmp/appium.port)"
    printf '\033[1;38;5;85m$\033[0m adb devices\n'
    adb devices
    printf '\033[1;38;5;85m$\033[0m ./verify_boot.sh\n'
    ./verify_boot.sh
    printf '\n'
else
    printf 'Run ./start_emu.sh to launch Android with KVM.\n\n'
fi
exec bash --norc -i
