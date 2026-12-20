#!/usr/bin/env bash
# Hardware acceptance test. Docker needs KVM. No Mac SDK or network to a host device.
set -euo pipefail
image="${1:-android-emulator:local}"
gid="${KVM_GID:-}"
if [[ -z "$gid" ]]; then
    [[ -c /dev/kvm ]] || { echo "Set KVM_GID to the KVM group ID on the Docker engine." >&2; exit 1; }
    gid=$(stat -c '%g' /dev/kvm)
fi
limit="${EMULATOR_TIMEOUT:-1200}"
[[ "$limit" =~ ^[1-9][0-9]{0,4}$ ]] || exit 2
cid=$(docker run -d --init --network none --device /dev/kvm --group-add "$gid" \
    -e EMULATOR_TIMEOUT="$limit" "$image")
trap '
    if [[ $? != 0 ]]; then docker logs --tail 50 "$cid" >&2; fi
    docker rm -f "$cid" >/dev/null
' EXIT
[[ $(docker inspect -f '{{.HostConfig.NetworkMode}} {{len .Mounts}} {{.HostConfig.Privileged}}' "$cid") == 'none 0 false' ]]
echo 'Booting with no external network, no host mounts and no privileged mode.'
while (( SECONDS < limit + 275 )); do
    case "$(docker inspect -f '{{.State.Status}} {{.State.Health.Status}}' "$cid")" in
        'running healthy')
            docker exec "$cid" /verify_boot.sh
            docker exec "$cid" timeout 120 adb shell am start -W -n com.android.settings/.Settings |
                grep -F 'Status: ok'
            echo 'PASS  Settings launched offline in the Android container.'
            exit 0 ;;
        'running '*) sleep 5 ;;
        *) echo "Container exited before boot." >&2; exit 1 ;;
    esac
done
echo "Container failed to become healthy." >&2
exit 1
