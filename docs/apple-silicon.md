# Apple silicon test results

Tested on an Apple M4 Pro running macOS 27.2.1, with Lima 2.3.1, Ubuntu 24.04 ARM64 and Docker Engine. The launcher used the repository's [VM template](../lima-android.yaml) and [ARM64 device profile](../arm64.ini). The VM was named `avd` for this run. The default is `android-kvm`.

## Does the emulator run inside Docker?

The isolated test uses `docker run --network none`. It checks that Docker reports zero mounts and privileged mode is off. Only `/dev/kvm` is passed to the non-root container. The ADB command runs via `docker exec`. With no network interface to the Mac, the container cannot reach a host ADB server.

```sh
./macos.sh test-offline
```

```text
Booting with no external network, no host mounts and no privileged mode.
PASS  qemu-system-aarch64-headless (PID 23) owns /dev/kvm
PASS  emulator-5554 Android 16 arm64-v8a sys.boot_completed=1
Status: ok
PASS  Settings launched offline in the Android container.
```

The process ID can change. [The verifier](../verify_boot.sh) finds the QEMU executable in the container's `/proc`, checks its open file descriptors and queries Android's boot state, QEMU flag and ABI.

## Does a WebDriver session work?

A separate run published only Appium on Mac loopback port 4743. This run used a cached image and a new Android data partition. The time below excludes image build and VM provisioning.

```sh
export APPIUM_PORT=4743
./macos.sh up
./macos.sh verify
python3 tests/session.py
./macos.sh adb exec-out screencap -p > settings.png
./macos.sh down
```

```text
2026-12-20T18:14:26Z READY [start_emu] emulator-5554 booted in 46s.
2026-12-20T18:14:29Z READY [start_emu] Android home screen is in focus.
2026-12-20T18:14:32Z READY [start_appium] Appium is ready on port 4743. GET /status
PASS  Opened Android Settings and read its UI with UiAutomator2.
```

The [test](../tests/session.py) checks for `com.android.settings` in the XML hierarchy and closes its WebDriver session. A separate APK installation using `./macos.sh install` also succeeded.

<img src="android-settings.png" alt="Android 16 Settings on the containerized ARM64 emulator after the Appium test" width="300">

## Scope

This validates headless AOSP on one M4 Pro. Cold boot duration varies by machine. The ARM64 device uses the emulator's built-in modem because the external simulator failed to resolve IPv6 loopback on a network-isolated container. Cellular, Bluetooth, Google Play services and the graphical emulator window were outside the test.

[Back to setup](../README.md#apple-silicon)
