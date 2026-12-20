#!/usr/bin/env bash
# Portable contract tests. No SDK, external services or connected devices required.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./script_utils.sh
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export TMPDIR="$sandbox" PATH="$sandbox:$PATH" NO_COLOR=1
unset ADB_SERVER_SOCKET ANDROID_SERIAL APPIUM_PORT ANDROID_MODE VNC_PASSWORD EMULATOR_TIMEOUT
export CONTAINER_ARCH=arm64
count=0
pass() {
    count=$((count + 1))
    printf 'ok %d - %s\n' "$count" "$1"
}
reject() {
    local expected="$1"
    shift
    if "$@" >"$sandbox/out" 2>"$sandbox/err"; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
    grep -F "$expected" "$sandbox/err" >/dev/null || { cat "$sandbox/err" >&2; exit 1; }
    [[ ! -s "$sandbox/out" ]]
    pass "$expected"
}

cat >"$sandbox/adb" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$TMPDIR/adb.calls"
case "$*" in
    devices) exit "${ADB_RESULT:-0}" ;;
    "-s emulator-5564 shell getprop sys.boot_completed") printf '%s\r\n' "${BOOT_STATE:-1}" ;;
    *) exit 1 ;;
esac
STUB
cat >"$sandbox/appium" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$TMPDIR/args"
sleep 0.3
STUB
cat >"$sandbox/curl" <<'STUB'
#!/usr/bin/env bash
echo "{\"value\":{\"ready\":${SERVER_READY:-true}}}"
STUB
cat >"$sandbox/timeout" <<'STUB'
#!/usr/bin/env bash
shift
exec "$@"
STUB
cat >"$sandbox/emulator" <<'STUB'
#!/usr/bin/env bash
echo "$*" > "$TMPDIR/emulator.args"
echo 'simulated crash'
exit 1
STUB
chmod +x "$sandbox"/{adb,appium,curl,timeout,emulator}

for port in 1 4723 65535; do is_valid_port "$port"; done
for port in '' 0 -1 08 65536 1.5 abc 1000000000000000000; do
    if is_valid_port "$port"; then echo "Accepted invalid port '$port'"; exit 1; fi
done
pass 'port boundaries and invalid inputs'
log_info 'probe' >"$sandbox/out" 2>"$sandbox/err"
[[ ! -s "$sandbox/out" ]]
grep -Eq '^[0-9-]+T[0-9:]+Z INFO +\[run\] probe$' "$sandbox/err"
pass 'UTC log format on stderr, no ANSI escapes'

reject 'APPIUM_PORT must be' env APPIUM_PORT=65536 ./start_appium.sh
reject 'ANDROID_MODE must be' env ANDROID_MODE=typo ./start_android.sh
reject 'A display is required' env -u DISPLAY ./start_emu.sh
reject 'Unset ADB_SERVER_SOCKET' env ADB_SERVER_SOCKET=tcp:host:5037 ./start_emu_headless.sh
reject 'Emulator exited before boot' env EMULATOR_NAME=android-arm64 HW_ACCEL_OVERRIDE=off ./start_android.sh
grep -F -- '-avd android-arm64' "$sandbox/emulator.args" >/dev/null
grep -F -- '-feature -Vulkan' "$sandbox/emulator.args" >/dev/null
grep -F -- '-no-window' "$sandbox/emulator.args" >/dev/null
grep -F -- '-ModemSimulator' "$sandbox/emulator.args" >/dev/null
pass 'ARM64 boots the bundled headless Android device by default'
reject 'A remote ADB server cannot verify a local boot' env ADB_SERVER_SOCKET=tcp:host:5037 ./verify_boot.sh
if ./macos.sh --attach emulator-5554 >"$sandbox/out" 2>&1; then exit 1; fi
grep -F 'Usage: ./macos.sh' "$sandbox/out" >/dev/null
pass 'Mac launcher refuses host attachment'
reject 'Set VNC_PASSWORD' ./start_vnc.sh
reject 'Select one ANDROID_SERIAL' env ANDROID_MODE=remote ./start_android.sh
reject 'Select one ANDROID_SERIAL' env ANDROID_MODE=remote ANDROID_SERIAL='x"y' ./start_android.sh
reject 'Use ADB_SERVER_SOCKET' env ADB_SERVER_SOCKET=wrong ./start_android.sh
reject 'Invalid ADB server port' env ADB_SERVER_SOCKET=tcp:host:65536 ./start_android.sh
reject 'EMULATOR_PORT must be even' env CONTAINER_ARCH=amd64 EMULATOR_PORT=5555 ./start_emu_headless.sh
reject 'Emulator exited before boot' env CONTAINER_ARCH=amd64 HW_ACCEL_OVERRIDE='-accel off' ./start_emu_headless.sh
grep -F -- '-no-window' "$sandbox/emulator.args" >/dev/null
grep -F -- '-accel off' "$sandbox/emulator.args" >/dev/null

ANDROID_MODE=appium APPIUM_PORT=null ./start_android.sh >"$sandbox/out" 2>"$sandbox/err"
grep -Fx 4723 "$sandbox/args" >/dev/null
[[ ! -s "$sandbox/out" ]]
pass 'explicit server mode starts standalone Appium on 4723'

export ANDROID_SERIAL=emulator-5564 ADB_SERVER_SOCKET=tcp:host.docker.internal:5037
reject 'ADB is unreachable' env ADB_RESULT=1 ./start_android.sh
reject 'EMULATOR_TIMEOUT must be' env EMULATOR_TIMEOUT=0 ./start_android.sh
reject 'did not boot in 1s' env EMULATOR_TIMEOUT=1 BOOT_STATE=0 ./start_android.sh
APPIUM_PORT=4743 ./start_android.sh >"$sandbox/out" 2>"$sandbox/err"
grep -F 'Appium is ready on port 4743' "$sandbox/err" >/dev/null
grep -Fx 4743 "$sandbox/args" >/dev/null
grep -Fx '{"appium:remoteAdbHost":"host.docker.internal","appium:adbPort":5037,"appium:udid":"emulator-5564","appium:suppressKillServer":true}' "$sandbox/args" >/dev/null
if grep -Eq 'emu kill|kill-server|^shell' "$sandbox/adb.calls"; then exit 1; fi
pass 'remote ADB and UiAutomator2 use the requested device and host'

if ./healthcheck.sh; then exit 1; fi
echo 4743 >"$sandbox/appium.port"
echo emulator-5564 >"$sandbox/android.serial"
./healthcheck.sh
if BOOT_STATE=0 ./healthcheck.sh || SERVER_READY=false ./healthcheck.sh; then exit 1; fi
pass 'health requires both a ready server and a booted device'
printf '1..%d\n' "$count"
