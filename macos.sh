#!/usr/bin/env bash
# Apple silicon: a private Linux Docker engine provides /dev/kvm to the container.
# No Android SDK, emulator, ADB server or private keys are required on macOS.
set -euo pipefail
caller_dir="$PWD"
cd "$(dirname "$0")"
source ./script_utils.sh

usage() {
    cat <<'HELP'
Usage: ./macos.sh [up|vnc|logs|status|verify|test-offline|adb ...|install FILE.apk|down]
  up       Build and boot the Android container, then wait for Appium (default).
  vnc      Boot Android with Appium and a password-protected VNC desktop.
  logs     Follow emulator and Appium startup.
  status   Show the container and its health.
  verify   Confirm QEMU, KVM and a booted Android device in this container.
  test-offline  Boot a disposable container with networking disabled and open Settings.
  adb      Run ADB inside the Android container, e.g. ./macos.sh adb devices -l
  install  Copy a local APK into the container and install it on Android.
  down     Remove the container and stop the dedicated VM. Keep the image cache.
Requires a Mac with nested virtualization (M3 or later, macOS 15+),
Lima 2.3+ and Docker CLI with Compose v2 or newer.
HELP
}

action="${1:-up}"
case "$action" in
    --help|-h|help) usage; exit 0 ;;
    up|vnc|logs|status|verify|test-offline|down) [[ $# -le 1 ]] || { usage; exit 2; } ;;
    adb) shift ;;
    install)
        [[ $# == 2 ]] || { usage; exit 2; }
        apk="$2"
        if [[ "$apk" != /* ]]; then apk="$caller_dir/$apk"; fi
        [[ -f "$apk" && -r "$apk" ]] || abort_with_error "Cannot read APK file $apk."
        ;;
    *) usage; exit 2 ;;
esac
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] ||
    abort_with_error "Run this launcher in a native Apple silicon terminal."
require_command limactl
require_command docker
docker compose version >/dev/null || abort_with_error "Install the Docker Compose CLI plugin."
vm="${ANDROID_LIMA_VM:-android-kvm}"
[[ "$vm" =~ ^[a-z][a-z0-9-]*$ ]] || abort_with_error "Invalid ANDROID_LIMA_VM."
port="${APPIUM_PORT:-4723}"
is_valid_port "$port" || abort_with_error "APPIUM_PORT must be 1–65535."
limit="${EMULATOR_TIMEOUT:-1200}"
[[ "$limit" =~ ^[1-9][0-9]{0,4}$ ]] || abort_with_error "Invalid EMULATOR_TIMEOUT."

overrides=(-f docker-compose.yml -f compose.kvm.yml)
if [[ "$action" == vnc ]]; then
    VNC_PORT="${VNC_PORT:-5900}"
    is_valid_port "$VNC_PORT" || abort_with_error "VNC_PORT must be 1–65535."
    [[ "$VNC_PORT" != "$port" && "$port" != 5900 ]] ||
        abort_with_error "Appium and VNC need separate ports. VNC uses port 5900 inside Docker."
    VNC_PASSWORD="${VNC_PASSWORD:-}"
    if [[ -z "$VNC_PASSWORD" && -t 0 ]]; then
        read -r -s -p "Temporary VNC password (8 characters): " VNC_PASSWORD
        printf '\n' >&2
    fi
    [[ "$VNC_PASSWORD" =~ ^[[:graph:]]{8}$ && "$VNC_PASSWORD" != __EMPTY__ ]] ||
        abort_with_error "Set VNC_PASSWORD to eight printable characters without spaces."
    export VNC_PORT VNC_PASSWORD
    overrides+=(-f compose.vnc.yml)
fi

state=$(limactl list --format '{{.Name}} {{.Status}}' | awk -v vm="$vm" '$1 == vm { print $2 }')
if [[ "$action" == up || "$action" == vnc || "$action" == test-offline ]]; then
    if [[ $(sysctl -n machdep.cpu.brand_string) =~ ^Apple[[:space:]]M[12]([^0-9]|$) ]] || (( $(sw_vers -productVersion | cut -d. -f1) < 15 )); then
        abort_with_error "Nested virtualization requires Apple M3 or later and macOS 15 or later."
    fi
    if [[ -z "$state" ]]; then
        log_info "Creating the dedicated ARM64 Docker VM '$vm' with nested virtualization."
        limactl start -y --name="$vm" ./lima-android.yaml
    elif [[ "$state" == Stopped ]]; then
        limactl start -y "$vm"
    elif [[ "$state" != Running ]]; then
        abort_with_error "Lima VM $vm is $state. Check limactl list."
    fi
elif [[ "$state" != Running ]]; then
    if [[ "$action" == down || "$action" == status ]]; then
        log_info "VM $vm is not running."
        exit 0
    fi
    abort_with_error "Start the container with ./macos.sh up first."
fi

# Never change the active Docker context or use host ADB settings.
unset DOCKER_CONTEXT DOCKER_TLS_VERIFY DOCKER_CERT_PATH
dir=$(limactl list "$vm" --format '{{.Dir}}')
[[ -S "$dir/sock/docker.sock" ]] || abort_with_error "Missing Docker socket in the dedicated Lima VM."
export DOCKER_HOST="unix://$dir/sock/docker.sock"
unset ANDROID_SERIAL ADB_SERVER_SOCKET DOCKER_DEFAULT_PLATFORM
export ANDROID_MODE=emulator
export APPIUM_PORT="$port" EMULATOR_TIMEOUT="$limit"
export ANDROID_IMAGE=android-emulator:arm64-kvm
KVM_GID=$(limactl shell "$vm" -- stat -c '%g' /dev/kvm) ||
    abort_with_error "No /dev/kvm in $vm. Check that the Mac supports nested virtualization."
export KVM_GID
compose() {
    docker compose -p android-kvm "${overrides[@]}" "$@"
}
case "$action" in
    up|vnc|test-offline)
        log_info "Building Android, ADB and Appium inside the dedicated Docker engine."
        compose build android-service
        if [[ "$action" == test-offline ]]; then
            if [[ -n $(compose ps -q android-service) ]]; then
                abort_with_error "A device is already running. Run ./macos.sh down before starting the isolated test."
            fi
            exec ./tests/isolated.sh "$ANDROID_IMAGE"
        fi
        log_info "Booting Android inside Docker. Follow startup with ./macos.sh logs."
        if ! compose up --no-build --wait --wait-timeout "$((limit + 275))"; then
            compose logs --tail 60 android-service >&2
            exit 1
        fi
        compose exec -T android-service /verify_boot.sh
        curl -fsS --retry 5 --retry-connrefused --max-time 4 "http://127.0.0.1:$port/status" |
            grep -Eq '"ready"[[:space:]]*:[[:space:]]*true' ||
            abort_with_error "Appium is healthy inside Docker but unavailable on the Mac. Check port $port and Lima forwarding."
        log_success "Appium is available at http://127.0.0.1:$port"
        if [[ "$action" == vnc ]]; then
            if ! IFS= read -r -t 5 banner <"/dev/tcp/127.0.0.1/$VNC_PORT" || [[ "$banner" != RFB* ]]; then
                abort_with_error "VNC did not answer on the Mac. Check VNC_PORT and Lima forwarding."
            fi
            log_success "Open vnc://127.0.0.1:$VNC_PORT in Screen Sharing or your VNC viewer."
        fi
        ;;
    verify) compose exec -T android-service /verify_boot.sh ;;
    adb) compose exec -T android-service adb "$@" ;;
    install)
        # The container shell owns this temporary file and expands its name.
        # shellcheck disable=SC2016
        compose exec -T android-service bash -ec '
            tmp=$(mktemp /tmp/app.XXXXXXXX.apk)
            trap "rm -f -- $tmp" EXIT
            cat >"$tmp"
            adb install -r "$tmp"
        ' < "$apk"
        ;;
    status) compose ps --all ;;
    logs) compose logs -f android-service ;;
    down) compose down; limactl stop "$vm" ;;
esac
