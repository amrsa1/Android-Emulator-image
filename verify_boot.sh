#!/usr/bin/env bash
# Run in the Android container. Appium /status alone cannot prove a local boot.
set -euo pipefail
cd "$(dirname "$0")"
source ./script_utils.sh

[[ -z "${ADB_SERVER_SOCKET:-}" ]] || abort_with_error "A remote ADB server cannot verify a local boot."
pid=''
for exe in /proc/[0-9]*/exe; do
    binary=$(readlink "$exe" 2>/dev/null || true)
    if [[ "$binary" == "$ANDROID_HOME"/emulator/qemu/*/qemu-system-* ]]; then
        pid=${exe%/exe}
        pid=${pid##*/}
        break
    fi
done
[[ -n "$pid" ]] || abort_with_error "No Android QEMU process in this container."
if ! readlink /proc/"$pid"/fd/* 2>/dev/null | grep -Fx /dev/kvm >/dev/null; then
    abort_with_error "QEMU has no open /dev/kvm descriptor."
fi
serial="emulator-${EMULATOR_PORT:-5554}"
prop() { timeout 12 adb -s "$serial" shell getprop "$1" | tr -d '\r'; }
[[ $(prop sys.boot_completed) == 1 ]] || abort_with_error "Android has not finished booting."
[[ $(prop ro.kernel.qemu) == 1 ]] || abort_with_error "Expected an Android emulator."
abi=$(prop ro.product.cpu.abi)
case "$CONTAINER_ARCH:$abi" in
    arm64:arm64-v8a|amd64:x86_64) ;;
    *) abort_with_error "Unexpected ABI $abi for $CONTAINER_ARCH." ;;
esac
release=$(prop ro.build.version.release)
printf 'PASS  %s (PID %s) owns /dev/kvm\n' "${binary##*/}" "$pid"
printf 'PASS  %s Android %s %s sys.boot_completed=1\n' "$serial" "$release" "$abi"
