# Android Emulator & Appium · Operations guide

[Quick start](../README.md) · [Settings](#runtime-settings) · [Desktop](#desktop-mode) · [Troubleshooting](#troubleshooting) · [Tests](#testing-and-ci)

## What runs where

```mermaid
flowchart TB
    client[Mac · WebDriver client] -->|127.0.0.1 port 4723| server
    subgraph vm[Dedicated Lima Linux VM]
      kvm[Linux /dev/kvm]
      subgraph container[Docker container · non-root]
        server[Appium] --> adb[ADB server]
        adb --> phone[Android guest · UiAutomator2]
        qemu[Android Emulator · QEMU] --> phone
      end
      kvm --> qemu
    end
```

The launcher uses a separate Linux Docker engine with [Lima's nested virtualization option](https://github.com/lima-vm/lima/blob/master/templates/default.yaml#L684-L697). It forwards the engine's Unix socket into the private VM directory. The Mac's Docker context is unchanged. Android's console, ADB and UiAutomator2 ports stay inside Docker. Appium is published on loopback. VNC mode also publishes the desktop on loopback.

The VM has four CPUs, 6 GiB of RAM and a 26 GiB sparse disk. The [template](../lima-android.yaml) disables Mac directory mounts, host loopback access and SSH agent forwarding. Docker builds send only the files allowed by [.dockerignore](../.dockerignore). Each container has its own writable AVD disk. `./macos.sh down` removes it, stops the VM and keeps the image cache. Use a dedicated VM name if overriding the default.

## Runtime settings

| Variable | Default | Effect |
| --- | --- | --- |
| `ANDROID_LIMA_VM` | `android-kvm` | Dedicated Lima instance used by the Mac launcher |
| `APPIUM_PORT` | `4723` | Appium port inside Docker and on the host |
| `APPIUM_LOG_LEVEL` | `warn` | Set to `info` or `debug` to inspect requests. Remove sensitive data before sharing logs. |
| `EMULATOR_TIMEOUT` | `1200` | Maximum seconds for the boot flag. The ARM64 launcher also waits up to three minutes for the home screen. |
| `EMULATOR_PORT` | `5554` | Even console port from 5554 to 5682 inside Docker |
| `HW_ACCEL_OVERRIDE` | `-accel on` | `-accel off` is for diagnostics. The Mac launcher requires KVM. |
| `GPU_MODE` | `swiftshader_indirect` on ARM64, `software` on AMD64 | Headless graphics renderer |
| `VNC_PORT` | `5900` | Loopback port for the VNC viewer. The container listens on 5900. |
| `VNC_PASSWORD` | required for VNC | Use a temporary password. Classic VNC uses only the first eight characters. |
| `NO_COLOR` | unset | Set to `1` to disable terminal colors. Redirected logs always use plain text. |

The [Compose service](../docker-compose.yml) lists which options it forwards. For others, use `docker run -e`. The Mac launcher always selects the embedded emulator. It clears inherited host ADB settings. For a server-only image check, use `docker run --rm -e ANDROID_MODE=appium android-emulator:local`. This explicit mode checks Appium alone.

### Example on a different port

```sh
export APPIUM_PORT=4743
./macos.sh up
./macos.sh status
./macos.sh verify
python3 tests/session.py
./macos.sh down
```

### Logs and health

```sh
./macos.sh logs
./macos.sh adb shell getprop sys.boot_completed
./macos.sh adb logcat -d -t 100
./macos.sh adb exec-out screencap -p > screen.png
```

Startup messages use UTC, severity and the script name on stderr. The emulator writes detailed output to `/tmp/android-emulator.log` in the container. Docker health checks the selected Android device and the Appium `/status` endpoint. `./macos.sh verify` checks QEMU and KVM ownership. Use `tests/session.py` to verify the complete UI path.

## Desktop mode

### Apple silicon

Use `./macos.sh vnc` for a fresh device with a visible emulator, terminal and Appium. Enter an eight-character temporary password at the hidden prompt. For automation, you can supply `VNC_PASSWORD` through the environment. Anyone with access to the Docker engine can inspect environment variables. Keep the ports on loopback and use a temporary password you do not use elsewhere.

```sh
./macos.sh vnc
open vnc://127.0.0.1:5900
python3 tests/session.py
```

A VNC viewer can connect to `127.0.0.1:5900` while the Appium test runs. The terminal on the right shares the container's ADB server. Type `adb shell input keyevent HOME` there to return to the Android home screen. Closing the viewer disconnects it. `./macos.sh down` removes the device and stops the dedicated VM.

### Linux

With a native KVM host, set a temporary password and add the VNC override **after** the KVM override. Keep the same environment for `docker compose down`.

```bash
export KVM_GID="$(stat -c '%g' /dev/kvm)"
export COMPOSE_FILE=docker-compose.yml:compose.kvm.yml:compose.vnc.yml
read -rs -p 'Temporary VNC password (8 characters): ' VNC_PASSWORD
export VNC_PASSWORD
docker compose up --build --wait
```

Connect your VNC viewer to `127.0.0.1:5900`. To finish, run `docker compose down` and `unset VNC_PASSWORD`. Classic VNC uses the first eight characters and does not encrypt screen traffic. For a remote machine, use a secure tunnel. Avoid publishing VNC to the internet.

For a standalone headless emulator without Appium, run `/start_emu.sh --headless` inside a KVM-enabled container. This replaces the old headless wrapper. The original `/start_vnc.sh` entry point is still available for a standalone desktop. Set `ANDROID_MODE=vnc` to start the emulator and Appium automatically. Full VNC mode requires a listening VNC socket, a booted emulator and a ready Appium endpoint for Docker health.

## Versions and device profiles

| Component | ARM64 | AMD64 |
| --- | --- | --- |
| Android system image | Android 16 AOSP, SDK 36 r02, arm64-v8a | Android 17 Google Play, SDK 37.2, x86_64 |
| Android Emulator | [Community build 35.6.3](https://github.com/Changqing-JING/android-emulator-aarch64-linux/releases/tag/v2.12.0-19097-g85fa07f04ef) | Google stable at build time |
| SDK tooling | Native Debian ADB and fastboot 34.0.5, APK tools | Command-line Tools 24.0, Build Tools 37.0.0, stable Platform-Tools |
| Device | [Android ARM64](../arm64.ini), 720 × 1280, four vCPUs | Nexus 6 |

Both images use Debian 13, JDK 25, Node.js 26.15.1, npm 12.2.3, Appium 4.1.0 and UiAutomator2 10.8.8.

Google's [AOSP SDK package index](https://dl.google.com/android/repository/sys-img/android/sys-img2-3.xml) lists a minimum emulator version of 36.5.11 for SDK 37.2. The ARM64 build satisfies SDK 36's minimum of 35.4.9. The emulator and guest CPU must match the KVM host. Forcing `--platform linux/amd64` on Apple silicon cannot supply x86 KVM.

The AMD64 build accepts `API_LEVEL`, `TARGET`, `ARCH`, `BUILD_TOOLS`, `EMULATOR_NAME` and `EMULATOR_DEVICE`. For a tablet on x86-64, run the following command.

```sh
docker build --build-arg EMULATOR_NAME=pixel_c \
  --build-arg EMULATOR_DEVICE=pixel_c -t android-emulator:tablet .
```

## Troubleshooting

| Symptom | Action |
| --- | --- |
| No `/dev/kvm` | On Mac, use `./macos.sh up` and check the chip and OS requirements. On Linux, check `ls -l /dev/kvm` and use the KVM Compose override. |
| Docker Desktop shows no container | The launcher uses a private engine. Check `./macos.sh status`. |
| Low VM disk space | Check `limactl shell android-kvm -- df -h /` and the available space on the Mac. Remove unneeded test images only from that instance. |
| Slow cold boot | Use `./macos.sh logs` and `./macos.sh adb logcat -b events -t 20`. Wait for the home screen before running tests. |
| APK installation fails | Supply a local path to `./macos.sh install`. Check available guest storage with `./macos.sh adb shell df -h /data` and include ARM64 native libraries in your APK. |
| VNC port conflict | Use `VNC_PORT=5901 ./macos.sh vnc` and `open vnc://127.0.0.1:5901`. Check for an existing Screen Sharing service on port 5900. |
| Appium port conflict | Set `APPIUM_PORT` before starting the service and use the same value in the test terminal. |
| Bluetooth or modem features unavailable | The ARM64 profile targets UI automation. Validate hardware-specific behavior separately on a real device. |

## Testing and CI

```sh
./tests/run.sh
docker build -t android-emulator:local .
./tests/image.sh
./tests/isolated.sh
```

On the Mac, run `./macos.sh test-offline` with the main container stopped. It runs the last test in the dedicated VM. Use `./macos.sh down` afterwards.

The first command runs offline shell tests. The image test checks native tools, Appium and VNC authentication. The last test needs KVM. It starts a disposable container with `--network none`, verifies zero mounts and unprivileged mode, checks the local QEMU process and Android boot flag, then launches Settings. When targeting a remote Docker engine, set `KVM_GID` to the numeric group of that engine's `/dev/kvm`.

[GitHub Actions](../.github/workflows/docker-image.yml) builds both architectures and runs the image checks. The x86-64 job boots Android with KVM and runs the Appium UI test. For a Mac release, run the launcher, `verify` and `python3 tests/session.py` on real Apple silicon. See the [release checklist](publishing.md).
