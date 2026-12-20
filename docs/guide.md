# Android Emulator & Appium · Operations guide

[Quick start](../README.md) · [Settings](#runtime-settings) · [Desktop](#desktop-mode) · [Troubleshooting](#troubleshooting) · [Tests](#testing-and-ci)

## Existing devices

On macOS, run `adb devices -l` and use the exact serial from the first column. Unlock the device and accept its debugging prompt. To leave the device running after the test, use attach mode.

```sh
./macos.sh --attach emulator-5554
```

If Android Studio installed the SDK elsewhere, set `ANDROID_HOME`. To create a clean test AVD from an already installed ARM64 Google Play image, use Android Studio’s Device Manager or the following command. The command-line option needs the Android SDK Command-line Tools and Java.

```sh
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
echo no | "$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager" create avd \
  --name TestMac37 --device pixel_6 \
  --package 'system-images;android-37.2;google_apis_playstore;arm64-v8a'
./macos.sh --headless TestMac37
```

To manage the emulator yourself with Docker Desktop, start it first. Then point the container at the Mac’s ADB server. Run `docker compose down` to stop Appium.

```sh
adb start-server
ANDROID_MODE=remote ANDROID_SERIAL=emulator-5554 \
  ADB_SERVER_SOCKET=tcp:host.docker.internal:5037 \
  docker compose up --build
```

For an Appium server with no device requirement, use `ANDROID_MODE=appium docker compose up --build`. A healthy standalone server only means Appium is listening. Give it a reachable device before creating a session. An ARM64 Linux container includes native ADB, fastboot and APK tools. It has no bundled AVD.

Keep port 5037 private. A remote ADB server can control its authorized devices. Use a trusted container and a private connection that also carries ADB-forwarded ports. On Docker Desktop, keep the Mac’s ADB server bound to localhost. The launcher does not use `adb -a` or copy your keys.

## Runtime settings

| Variable | Default | Scope and effect |
| --- | --- | --- |
| `ANDROID_MODE` | `auto` | The image selects `remote` when a socket is provided, otherwise `appium` on ARM64 and `emulator` on AMD64. The Mac launcher selects `remote`. |
| `ANDROID_SERIAL` | unset | Required in remote mode. The launcher sets this for you. |
| `ADB_SERVER_SOCKET` | unset | Remote mode defaults to `tcp:host.docker.internal:5037`. Leave unset on the Mac when using the launcher. |
| `APPIUM_PORT` | `4723` | Changes the server and published port. Use the same value in the test terminal. |
| `APPIUM_LOG_LEVEL` | `warn` | Set to `info` or `debug` to see Appium requests. Scrub logs before sharing. |
| `EMULATOR_TIMEOUT` | `300` | Seconds to wait for the selected device to report `sys.boot_completed=1`. |
| `EMULATOR_PORT` | `5554` | Even console port from 5554 to 5682. The following port must also be free. |
| `HW_ACCEL_OVERRIDE` | `-accel on` | Linux emulator only. `-accel off` is for diagnostics and can be very slow. |
| `GPU_MODE` | `software` | Linux emulator renderer. |
| `VNC_PASSWORD` | required for VNC | Use a unique, temporary password. Classic VNC uses the first eight characters. |
| `NO_COLOR` | unset | Set to `1` to disable terminal colors. Redirected startup logs use plain text automatically. |

Compose passes the server settings listed in [docker-compose.yml](../docker-compose.yml). For other overrides, use `docker run -e` or add them to the service environment. On macOS, a second device needs distinct emulator and Appium ports.

```sh
EMULATOR_PORT=5564 APPIUM_PORT=4743 ./macos.sh --headless TestMac37
# In another terminal
APPIUM_PORT=4743 python3 tests/session.py
```

### Reading the logs

```text
2026-12-20T17:20:12Z INFO  [start_appium] Waiting for emulator-5564 to boot (limit 300s).
2026-12-20T17:20:29Z READY [start_appium] emulator-5564 booted in 17s.
2026-12-20T17:20:29Z INFO  [start_appium] Starting Appium on port 4743.
2026-12-20T17:20:30Z READY [start_appium] Appium is ready on port 4743. GET /status
```

The second `READY` confirms that Appium answered the HTTP probe. Docker health also checks the selected Android device when one is configured. The Mac launcher prints the native emulator log path. Inside the Linux container, see `/tmp/android-emulator.log`.

## Desktop mode

On Linux x86-64, build the image and set `VNC_PASSWORD` in your shell. The following command binds VNC to localhost. Keep it local or use a secure tunnel. The VNC password alone does not encrypt screen traffic.

```sh
docker build -t android-emulator:local .
docker run --rm --init --device /dev/kvm --group-add "$(stat -c '%g' /dev/kvm)" \
  -p 127.0.0.1:5900:5900 -e VNC_PASSWORD \
  android-emulator:local ./start_vnc.sh
```

Connect a VNC viewer to `127.0.0.1:5900`. In the desktop terminal, run `./start_emu.sh` for a visible emulator or `./start_emu.sh --appium` to include Appium. For host access to that server, publish `-p 127.0.0.1:4723:4723` as well. On ARM64, omit the KVM options for a shell-only desktop. Use the native Mac window for Android.

## Custom images

Both images use Debian 13 (Trixie), Temurin JDK 25 LTS, Node.js 26.15.1 LTS, npm 12.2.3, Appium 4.1.0 and UiAutomator2 10.8.8. The ARM64 image uses Debian’s native ADB and fastboot 34.0.5. The emulator and the ADB server on a Mac come from your local Android SDK.

The AMD64 image verifies the Command-line Tools 24.0 archive with SHA-256. It installs the stable Android Emulator and Platform-Tools available at build time. For this release those were 37.3.10 and 37.0.3. For Android 17 use the full SDK package suffix, such as `37.2`, in `API_LEVEL`. Older SDKs keep their integer suffix, such as `36`.

Change the virtual device without downloading the SDK layer again.

```sh
docker build --build-arg EMULATOR_NAME=pixel_c \
  --build-arg EMULATOR_DEVICE=pixel_c \
  -t android-emulator:tablet .
```

The default AMD64 build uses `API_LEVEL=37.2`, `TARGET=google_apis_playstore`, `ARCH=x86_64`, `BUILD_TOOLS=37.0.0`, `EMULATOR_NAME=nexus` and `EMULATOR_DEVICE=Nexus 6`. `ARCH` selects the Android guest ABI. Docker chooses the image architecture separately. Mac AVD profiles come from Android Studio.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| No AVDs listed | Run `./macos.sh --list`. Check `ANDROID_HOME` and create an ARM64 AVD on the Mac. |
| Emulator ports busy | Attach to the running serial or choose a free even port with `EMULATOR_PORT`. |
| Remote ADB unavailable | Run `adb start-server` and `adb devices -l` on the Mac. Check Docker Desktop, VPN and firewall access to `host.docker.internal`. |
| Boot timeout | Confirm the serial and run `adb -s SERIAL shell getprop sys.boot_completed` on the host. A cold boot can take longer. |
| Appium warns that `remoteAdbHost` is deprecated | UiAutomator2 10.8.8 still uses that field to reach the forwarded session port. Replacing it with `adbHost` alone caused a session timeout in testing. Retest both launch and attach when upgrading. |
| Helper APK installation fails | Check `adb -s SERIAL shell df -h /data`. Try a fresh test AVD if storage is low. |
| `/dev/kvm` unavailable | Run `ls -l /dev/kvm` on the Linux host and use the [KVM override](../compose.kvm.yml). A Mac uses `./macos.sh`. |
| APK path missing | Appium resolves paths inside Docker. For local APKs, mount a directory read-only with `-v "$PWD/apks:/apks:ro"` and use `appium:app=/apks/example.apk` with the manual Docker workflow. |

## Upgrading

The image now starts its architecture-specific service by default. Pass `bash` explicitly for an interactive shell. Compose now publishes `127.0.0.1:4723`. Set `APPIUM_PORT=4725` to retain the former port. The root-level startup scripts remain available, including `./start_emu_headless.sh` for a Linux emulator without Appium. The obsolete Windows Dockerfile used a Linux base with a Windows target and has been removed. There is no Windows container release.

## Testing and CI

```sh
./tests/run.sh                           # Offline shell tests
docker build -t android-emulator:local .
./tests/image.sh                         # Appium, native tooling and VNC authentication
python3 tests/session.py                 # Requires a running Appium server and test device
```

The UI test opens Settings and may install Appium helper packages. Use a dedicated test device. [GitHub Actions](../.github/workflows/docker-image.yml) runs checks on pull requests and pushes to main. Native Linux runners build both architectures. The x86-64 job boots the emulator with KVM and runs the UI test. For a Mac release check, run the session test once with `--headless` and again with `--attach`. Confirm that stopping the attached session leaves the original device connected.

## Release checklist

After merging to main, use the manual **Android image** workflow with **publish** selected and Docker Hub credentials configured as `DOCKER_USERNAME` and `DOCKER_PASSWORD`. Verify the published manifests before using the [GitHub description, topics and Docker Hub copy](publishing.md). The workflow publishes image tags only. It leaves public descriptions and repository topics unchanged.
