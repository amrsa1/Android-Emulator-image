<div align="center">

# Android Emulator in Docker

**Boot Android and run Appium tests on Apple silicon and Linux.**

[![Docker](https://img.shields.io/badge/Docker-ARM64%20%2B%20AMD64-0969da?logo=docker&logoColor=white)](Dockerfile)
[![Android](https://img.shields.io/badge/Android-16%20%7C%2017-18794e?logo=android&logoColor=white)](#platforms)
[![Appium](https://img.shields.io/badge/Appium-4.1.0-654ff0)](https://appium.io/)
[![UiAutomator2](https://img.shields.io/badge/UiAutomator2-10.8.8-18794e)](https://github.com/appium/appium-uiautomator2-driver)
[![MIT](https://img.shields.io/badge/license-MIT-555)](LICENSE)

[Apple silicon](#apple-silicon) · [Linux KVM](#linux-kvm) · [First test](#first-test) · [Configuration](docs/guide.md) · [Troubleshooting](docs/guide.md#troubleshooting)

</div>

The Docker image contains an **Android Virtual Device (AVD), the emulator, ADB and Appium**. The emulator process runs inside the container. A single WebDriver endpoint at `http://127.0.0.1:4723` lets you automate Android with UiAutomator2.

On a Mac, [Lima](https://lima-vm.io/) starts a dedicated ARM64 Linux VM with nested virtualization. Docker Engine runs there and passes `/dev/kvm` to the container. Your Mac needs no Android Studio installation, Android SDK, AVD or ADB server. Your existing Docker context stays unchanged.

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
./macos.sh up
```

The first run downloads Ubuntu, Docker packages and the Android image. Allow 6 GiB of VM memory and at least 20 GiB of free disk space. A cold boot can take several minutes. Use `./macos.sh logs` in a second terminal to follow progress.

### Check where Android is running

```sh
./macos.sh verify
./macos.sh adb devices -l
./macos.sh adb shell getprop ro.product.cpu.abi
```

`verify` looks for the Android QEMU process inside the container, checks its open KVM file descriptor and reads `sys.boot_completed` through the container's own ADB. A running Appium server alone cannot pass this check.

For a stronger test, use `./macos.sh test-offline` before `up` or after `down`. The build downloads dependencies. The test itself boots a fresh container with `--network none`, zero mounts and no privileged mode, then opens Settings. It removes the test container on exit. Use `./macos.sh down` to stop the VM.

[See the M4 Pro test results](docs/apple-silicon.md)

### Install your APK and capture the screen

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

Use `docker compose down` in the same terminal when finished. For an interactive desktop, see [VNC](docs/guide.md#desktop-mode).

## First test

With the container ready, run the included Python 3 test. It uses the standard library.

```sh
python3 tests/session.py
```

The test creates a WebDriver session, opens Android Settings, finds `com.android.settings` in the UI hierarchy and deletes the session. Use the same Appium endpoint from your own suite with `platformName=Android` and `appium:automationName=UiAutomator2`.

[Runtime settings and logs](docs/guide.md) · [Image tests](docs/guide.md#testing-and-ci) · [Release notes for maintainers](docs/publishing.md) · [Original Medium walkthrough](https://medium.com/@Amr.sa/running-android-emulator-in-a-docker-container-19ecb68e1909)

The repository scripts are [MIT licensed](LICENSE). The emulator, system images and other dependencies retain their respective licenses. Review the [Android SDK terms](https://developer.android.com/studio/terms) before building or distributing an image.
