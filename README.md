<div align="center">

# Android Emulator & Appium for Docker

**Run Android UI tests on Apple silicon and Linux with one Appium endpoint.**

[![Docker image](https://img.shields.io/badge/Docker-AMD64%20%2B%20ARM64-0969da?logo=docker&logoColor=white)](https://hub.docker.com/r/amrka/android-emulator)
[![Appium](https://img.shields.io/badge/Appium-4.1.0-654ff0)](https://appium.io/)
[![UiAutomator2](https://img.shields.io/badge/UiAutomator2-10.8.8-18794e)](https://github.com/appium/appium-uiautomator2-driver)
[![MIT](https://img.shields.io/badge/license-MIT-555)](LICENSE)

[Apple silicon](#apple-silicon) · [Linux KVM](#linux-kvm) · [First test](#first-test) · [Configuration](docs/guide.md) · [Troubleshooting](docs/guide.md#troubleshooting)

</div>

On a **Mac**, the Android Emulator runs natively with Apple’s Hypervisor Framework. Docker runs Appium and UiAutomator2 and connects to the Mac’s ADB server. On **Linux x86-64**, the emulator and Appium run together in a KVM-enabled container.

The image includes Node.js 26 LTS, JDK 25 LTS and npm 12 on Debian 13. Both workflows serve WebDriver at `http://127.0.0.1:4723`. You can use the same test code on your laptop and in CI.

| I want to… | Start here |
| --- | --- |
| See the Android screen on my Mac | `./macos.sh My_AVD` |
| Run headless on Apple silicon | `./macos.sh --headless My_AVD` |
| Use an already running emulator or a USB phone | `./macos.sh --attach SERIAL` |
| Boot Android inside Docker on Linux | [Linux KVM](#linux-kvm) |
| Inspect the Linux desktop over VNC | [Desktop mode](docs/guide.md#desktop-mode) |

## Apple silicon

Start Docker Desktop. In Android Studio, install **Android Emulator** and **Android SDK Platform-Tools**. Open **Device Manager** and create a virtual phone with an `arm64-v8a` system image. Choose Android 17 (API 37.2) for the latest stable image. Existing Android 15 (API 35) devices also work.

```sh
git clone https://github.com/amrsa1/Android-Emulator-image.git
cd Android-Emulator-image
./macos.sh --list
```

Use a name from the list in place of `TestMac37`.

```sh
./macos.sh --headless TestMac37
```

Omit `--headless` to open the emulator window. The launcher builds a native ARM64 image, starts a read-only AVD instance and waits for Android to finish booting. Run your [first test](#first-test) in a second terminal when Appium reports `READY`. **Ctrl-C** stops the container and the instance this command started.

> [!TIP]
> Already have a device open? Run `adb devices -l` on your Mac, then `./macos.sh --attach emulator-5554` using the serial you see. An attached device stays running after Ctrl-C. Changes your tests make to it can persist.

<details>
<summary>Why does the emulator run on macOS?</summary>

Google ships a native Apple silicon emulator. Its Linux x86-64 emulator expects a different CPU and virtualization interface. Selecting `--platform linux/amd64` on a Mac changes which container binaries run, without providing an x86 KVM device.

```mermaid
flowchart LR
    Client["Your test"] -->|"localhost:4723"| Appium
    subgraph Docker ["Docker Desktop · ARM64"]
        Appium["Appium + UiAutomator2"]
    end
    subgraph Mac ["macOS · Apple silicon"]
        ADB["ADB server"] --> AVD["Android ARM64 AVD"]
    end
    Appium -->|"host.docker.internal:5037"| ADB
    Appium -->|"Forwarded UI commands"| ADB
```

The launcher keeps ADB on the Mac’s loopback interface. It needs no privileged container, copied ADB private key or host Appium installation. See [Android hardware acceleration](https://developer.android.com/studio/run/emulator-acceleration) and [Docker Desktop host networking](https://docs.docker.com/desktop/features/networking/networking-how-tos/#connect-a-container-to-a-service-on-the-host).

</details>

## Linux KVM

Use a Linux x86-64 host with Docker Compose v2 and a working `/dev/kvm`. From the repository root, run the following in one shell.

```sh
export KVM_GID="$(stat -c '%g' /dev/kvm)"
export COMPOSE_FILE=docker-compose.yml:compose.kvm.yml
docker compose up --build --wait --wait-timeout 360
```

The default build creates a Nexus 6 AVD with Android 17 (API 37.2), Google Play and the x86-64 system image. The first build downloads several gigabytes and accepts Android SDK licenses. The override grants access to the KVM device and its group. The container runs as a non-root user.

Run `docker compose logs -f` to watch startup and `docker compose down` to stop. For a different device, see [custom images](docs/guide.md#custom-images).

## First test

With the service running, check the server and open Android Settings through a real WebDriver session. The included test uses only Python 3’s standard library. It reads the UI hierarchy, confirms Settings is visible and deletes the session.

```sh
curl -fsS http://127.0.0.1:4723/status
python3 tests/session.py
```

```text
PASS  Opened Android Settings and read its UI with UiAutomator2.
```

For Appium Inspector or another WebDriver client, use server path `/` and these capabilities. The Mac launcher already selects the device.

```json
{
  "platformName": "Android",
  "appium:automationName": "UiAutomator2",
  "appium:appPackage": "com.android.settings",
  "appium:appActivity": ".Settings",
  "appium:noReset": true,
  "appium:forceAppLaunch": true,
  "appium:appWaitActivity": "*"
}
```

## More ways to run

- [Connect to an existing ADB server or run Appium alone](docs/guide.md#existing-devices)
- [Change ports, boot timeouts and log levels](docs/guide.md#runtime-settings)
- [Use VNC, build a tablet image or migrate from the previous release](docs/guide.md#desktop-mode)
- [Run the test suite and understand CI](docs/guide.md#testing-and-ci)

[MIT license](LICENSE) · [Report an issue](https://github.com/amrsa1/Android-Emulator-image/issues) · [Original walkthrough by Amr Salem](https://medium.com/@Amr.sa/running-android-emulator-in-a-docker-container-19ecb68e1909)
