#!/usr/bin/env bash
# Smoke-test a built image without KVM, a connected device, or published ports.
set -euo pipefail
image="${1:-android-emulator:local}"
cid=''
cleanup() {
    if [[ -n "$cid" ]]; then docker rm -f "$cid" >/dev/null; fi
}
trap cleanup EXIT
wait_ready() {
    for _ in {1..45}; do
        if docker exec "$cid" /healthcheck.sh >/dev/null 2>&1; then return; fi
        if [[ $(docker inspect -f '{{.State.Running}}' "$cid") == false ]]; then break; fi
        sleep 1
    done
    docker logs "$cid" >&2
    return 1
}

docker run --rm "$image" bash -ec '
    test "$(id -u)" != 0
    adb version
    java -version
    [[ $(java -version 2>&1) == *"version \"25."* ]]
    [[ $(node --version) == v26.* ]]
    [[ $(npm --version) == 12.* ]]
    [[ $(appium --version) == 4.1.0 ]]
    appium driver list --installed --json | grep -q uiautomator2
    emulator -list-avds | grep -Fx "$EMULATOR_NAME"
    case "$CONTAINER_ARCH" in
      arm64)
        test -x "$ANDROID_HOME/build-tools/debian/aapt2"
        fastboot --version
        emulator -no-window -version | grep -F "35.6.3"
        dir="$ANDROID_HOME/system-images/android-36/default/arm64-v8a"
        test -s "$dir/system.img"
        grep -Fx "AndroidVersion.ApiLevel=36" "$dir/source.properties"
        grep -Fx "abi.type=arm64-v8a" "$HOME/.android/avd/$EMULATOR_NAME.avd/config.ini"
        ;;
      amd64)
        grep -Eq "^Pkg.Revision[[:space:]]*=[[:space:]]*24[.]0" "$ANDROID_HOME/cmdline-tools/latest/source.properties"
        test -f "$ANDROID_HOME/platforms/android-37.2/android.jar"
        test -x "$ANDROID_HOME/build-tools/37.0.0/aapt2"
        grep -F "android-37.2/" "$HOME/.android/avd/$EMULATOR_NAME.avd/config.ini"
        ;;
      *) exit 1 ;;
    esac
'
cid=$(docker run -d --init -e ANDROID_MODE=appium -e APPIUM_PORT=4750 "$image")
wait_ready
docker exec "$cid" curl -fsS http://127.0.0.1:4750/status
echo
docker stop -t 10 "$cid" >/dev/null
cleanup
cid=''
echo 'PASS  Appium status and non-root Android tools'

cid=$(docker run -d --init -e VNC_PASSWORD=ci-only "$image" /start_vnc.sh)
wait_ready
if docker exec -e ANDROID_MODE=vnc "$cid" /healthcheck.sh; then
    echo 'Standalone VNC cannot satisfy the full Android health check.' >&2
    exit 1
fi
docker exec -e DISPLAY=:1 "$cid" bash -ec '
    wmctrl -l | grep -F "Android Console"
    if wmctrl -l | grep -Fi xmessage; then exit 1; fi
    exec 3<>/dev/tcp/127.0.0.1/5900
    read -r -t 4 greeting <&3
    [[ "$greeting" == RFB* ]]
    printf "RFB 003.008\n" >&3
    # RFB security handshake: one offered type, VNC authentication (2).
    [[ $(timeout 4 od -An -N2 -tu1 <&3 | xargs) == "1 2" ]]
'
echo 'PASS  VNC requires authentication'
