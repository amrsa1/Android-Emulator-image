<div align="center">

<h1>
  <a href="https://amrsa1.github.io/Android-Emulator-image/">
    <img src="docs/android-emulator-in-docker.png" width="100%" alt="Android Emulator in Docker for Apple silicon and Linux. Run Appium tests, watch over VNC or run headless in CI.">
  </a>
</h1>

[![Docker](https://img.shields.io/badge/Docker-ARM64%20%2B%20AMD64-0969da?logo=docker&logoColor=white)](Dockerfile)
[![Android](https://img.shields.io/badge/Android-16%20%7C%2017-18794e?logo=android&logoColor=white)](#platforms)
[![Appium](https://img.shields.io/badge/Appium-4.1.0-654ff0)](https://appium.io/)
[![UiAutomator2](https://img.shields.io/badge/UiAutomator2-10.8.8-18794e)](https://github.com/appium/appium-uiautomator2-driver)
[![MIT](https://img.shields.io/badge/license-MIT-555)](LICENSE)

[Apple silicon](#apple-silicon) · [VNC desktop](#vnc-desktop) · [Linux KVM](#linux-kvm) · [First test](#first-test) · [Configuration](docs/guide.md) · [Troubleshooting](docs/guide.md#troubleshooting)

</div>

The Docker image contains an **Android Virtual Device (AVD), the emulator, ADB and Appium**. The emulator process runs inside the container. A single WebDriver endpoint at `http://127.0.0.1:4723` lets you automate Android with UiAutomator2.

On a Mac, [Lima](https://lima-vm.io/) starts a dedicated ARM64 Linux VM with nested virtualization. Docker Engine runs there and passes `/dev/kvm` to the container. Your Mac needs no Android Studio installation, Android SDK, AVD or ADB server. Your existing Docker context stays unchanged.

[![VNC desktop from an Apple M4 Pro showing Android 16 Settings beside the container terminal with ADB, KVM and Appium running](docs/android-vnc.png)](docs/android-vnc.png)

*Live VNC session on an M4 Pro. Appium opened Android Settings on the left. The terminal on the right runs inside the same container.*

## Platforms

| Machine | Android in Docker | Requirements |
| --- | --- | --- |
| Apple silicon M3 or later | Android 16 AOSP · API 36 · `arm64-v8a` | macOS 15+, native ARM64 terminal, Lima 2.3+, Docker CLI with Compose |
| Apple silicon M1 or M2 | Unsupported by this launcher | [Nested virtualization](https://github.com/lima-vm/lima/blob/master/templates/default.yaml#L684-L697) requires a newer chip |
| Linux ARM64 | Same ARM64 image | ARM64 KVM host with `/dev/kvm` |
| Linux x86-64 | Android 17 Google Play · SDK 37.2 · `x86_64` | x86-64 KVM host with `/dev/kvm` |

> [!IMPORTANT]
> The ARM64 build is experimental. It pairs a [community Linux ARM64 Android Emulator build](https://github.com/Changqing-JING/android-emulator-aarch64-linux/releases/tag/v2.12.0-19097-g85fa07f04ef) with Google's Android 16 AOSP system image. Both downloads are pinned by SHA-256. This profile has no Play Store or Google Play services. Use the x86-64 profile if your app depends on them.

## Apple silicon

If you have Docker Desktop, its CLI and Compose plugin are enough. The launcher uses a separate Docker engine because the stock Desktop VM on the test Mac did not expose KVM. Install [Lima](https://lima-vm.io/docs/installation/) with Homebrew, then build from this branch.

```sh
brew install lima
docker compose version
git clone -b feat/apple-silicon-emulator https://github.com/amrsa1/Android-Emulator-image.git
cd Android-Emulator-image
```

Choose a mode before starting the device.

| Mode | Start | Use it for |
| --- | --- | --- |
| [VNC desktop](#vnc-desktop) | `./macos.sh vnc` | Interact with Android and watch Appium run |
| Headless | `./macos.sh up` | Run automation without a desktop |

The first run downloads Ubuntu, Docker packages and the Android image. Allow 6 GiB of VM memory and at least 20 GiB of free disk space. A cold boot can take several minutes. Use `./macos.sh logs` in a second terminal to follow progress.

## VNC desktop

If a headless container is running, save any data you need and run `./macos.sh down` first. Switching modes creates a fresh device.

```sh
./macos.sh vnc
open vnc://127.0.0.1:5900
```

Enter a temporary eight-character password when prompted, then use it again in the VNC viewer. The launcher starts the Android window, a terminal and Appium together. Click the phone to interact with it or run `python3 tests/session.py` on the Mac and watch Settings open.

| Service | Default address |
| --- | --- |
| VNC viewer | `127.0.0.1:5900` |
| Appium | `http://127.0.0.1:4723` |

If port 5900 is busy, start with `VNC_PORT=5901 ./macos.sh vnc` and connect to `vnc://127.0.0.1:5901`. Closing the viewer leaves Android running. Use `./macos.sh down` to remove the container and stop the VM.

[Linux VNC setup and troubleshooting](docs/guide.md#desktop-mode)

## Verify the device

```sh
./macos.sh verify
./macos.sh adb devices -l
./macos.sh adb shell getprop ro.product.cpu.abi
```

`verify` looks for the Android QEMU process inside the container, checks its open KVM file descriptor and reads `sys.boot_completed` through the container's own ADB. A running Appium server alone cannot pass this check.

For a stronger test, use `./macos.sh test-offline` before `up` or after `down`. The build downloads dependencies. The test itself boots a fresh container with `--network none`, zero mounts and no privileged mode, then opens Settings. It removes the test container on exit. Use `./macos.sh down` to stop the VM.

[See the M4 Pro test results](docs/apple-silicon.md)

## Install your APK and capture the screen

```sh
./macos.sh install ./app-debug.apk
./macos.sh adb shell am start -n com.android.settings/.Settings
./macos.sh adb exec-out screencap -p > settings.png
```

The APK is streamed into the container. No Mac directories are shared with the VM. When you finish, `./macos.sh down` removes the container and its Android data, then stops the VM. The built image stays cached.

## Linux KVM

From the repository root on a native Linux Docker host, pass the numeric group of the KVM device to the non-root container.

```sh
export KVM_GID="$(stat -c '%g' /dev/kvm)"
export COMPOSE_FILE=docker-compose.yml:compose.kvm.yml
docker compose up --build --wait
docker compose exec -T android-service /verify_boot.sh
```

Use `docker compose down` in the same terminal when finished. Add the [VNC Compose override](docs/guide.md#desktop-mode) for a visible emulator and terminal.

## First test

With the container ready, run the included Python 3 test. It uses the standard library.

```sh
python3 tests/session.py
```

The test creates a WebDriver session, opens Android Settings, finds `com.android.settings` in the UI hierarchy and deletes the session. Use the same Appium endpoint from your own suite with `platformName=Android` and `appium:automationName=UiAutomator2`.

### What you’ll see

<table>
  <tr>
    <th width="27%">Android screenshot</th>
    <th width="73%">Interacting over VNC</th>
  </tr>
  <tr>
    <td><a href="docs/android-settings.png"><img alt="Android Settings opened by UiAutomator2, captured directly through ADB" src="docs/android-settings.png" width="100%"></a></td>
    <td><a href="docs/android-vnc-apps.png"><img alt="Apps page opened with a click through VNC, showing Appium Settings in recently opened apps" src="docs/android-vnc-apps.png" width="100%"></a></td>
  </tr>
  <tr>
    <td>Settings after the Appium test.</td>
    <td>Click <strong>Apps</strong> in the VNC viewer. On this device, <strong>Appium Settings</strong> appears under recently opened apps.</td>
  </tr>
</table>

[Runtime settings and logs](docs/guide.md) · [Image tests](docs/guide.md#testing-and-ci) · [Release notes for maintainers](docs/publishing.md) · [Original Medium walkthrough](https://medium.com/@Amr.sa/running-android-emulator-in-a-docker-container-19ecb68e1909)

The repository scripts are [MIT licensed](LICENSE). The emulator, system images and other dependencies retain their respective licenses. Review the [Android SDK terms](https://developer.android.com/studio/terms) before building or distributing an image.

The Android robot in the banner is adapted from work created and shared by [Google](https://developer.android.com/distribute/marketing-tools/brand-guidelines) under the [Creative Commons Attribution 3.0 License](https://creativecommons.org/licenses/by/3.0/).
