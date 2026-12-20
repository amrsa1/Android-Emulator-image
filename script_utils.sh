#!/usr/bin/env bash
# Shared by the container and macOS (Bash 3.2). Keep stdout free for command output.
: "${LOG_NAME:=$(basename "$0" .sh)}"

log_message() {
    local level="$1" color="$2" reset=''
    shift 2
    if [[ -t 2 && -z "${NO_COLOR:-}" ]]; then
        reset=$'\033[0m'
    else
        color=''
    fi
    printf '%s %s%-5s%s [%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
        "$color" "$level" "$reset" "$LOG_NAME" "$*" >&2
}

log_info()    { log_message INFO  $'\033[36m' "$@"; }
log_success() { log_message READY $'\033[32m' "$@"; }
log_warn()    { log_message WARN  $'\033[33m' "$@"; }
log_error()   { log_message ERROR $'\033[31m' "$@"; }
abort_with_error() { log_error "$@"; exit 1; }

require_command() {
    command -v "$1" >/dev/null 2>&1 || abort_with_error "Missing command '$1'. Check your PATH."
}

is_valid_port() {
    [[ "$1" =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 ))
}

validate_console_port() {
    if ! is_valid_port "$1" || (( $1 < 5554 || $1 > 5682 || $1 % 2 != 0 )); then
        abort_with_error "EMULATOR_PORT must be even and between 5554 and 5682."
    fi
}

validate_serial() {
    [[ "$1" =~ ^[a-zA-Z0-9._:-]+$ ]] ||
        abort_with_error "Select one ANDROID_SERIAL from 'adb devices'."
}

is_arm64_arch() {
    local arch="${CONTAINER_ARCH:-$(uname -m)}"
    [[ "$arch" == arm64 || "$arch" == aarch64 ]]
}

# Only signal processes started by the current script.
stop_child() {
    local pid="$1"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
}

# Linux container only. Bound each ADB call too, in case a remote server hangs.
wait_for_boot() {
    local serial="$1" pid="${2:-}" logfile="${3:-}" limit="${EMULATOR_TIMEOUT:-1200}"
    local start=$SECONDS next=15 state='' elapsed remaining
    [[ "$limit" =~ ^[1-9][0-9]{0,4}$ ]] || abort_with_error "EMULATOR_TIMEOUT must be 1–99999 seconds."
    log_info "Waiting for $serial to boot (limit ${limit}s)."
    while true; do
        if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then
            tail -n 20 "$logfile" >&2 || true
            abort_with_error "Emulator exited before boot. Check $logfile."
        fi
        elapsed=$((SECONDS - start))
        if (( elapsed >= limit )); then
            if [[ -n "$logfile" ]]; then tail -n 20 "$logfile" >&2 || true; fi
            abort_with_error "$serial did not boot in ${limit}s. Check 'adb devices -l' and the selected serial."
        fi
        remaining=$((limit - elapsed))
        if (( remaining > 15 )); then remaining=15; fi
        state=$(timeout "$remaining" adb -s "$serial" shell getprop sys.boot_completed 2>/dev/null || true)
        if [[ "${state//$'\r'/}" == 1 ]]; then
            log_success "$serial booted in $((SECONDS - start))s."
            return
        fi
        if (( elapsed >= next )); then
            log_info "$serial is still booting (${elapsed}s elapsed)."
            next=$((elapsed + 15))
        fi
        sleep 1
    done
}
