# GitHub and Docker Hub listing

## GitHub About

Android Emulator and Appium in Docker for Apple silicon Macs and Linux. Run headless UI tests with UiAutomator2, native ARM64 AVDs and Linux KVM.

**Website** · [Docker Hub](https://hub.docker.com/r/amrka/android-emulator)

**Repository topics**

```text
android-emulator docker appium apple-silicon android-testing
uiautomator2 android-sdk arm64 macos docker-compose adb
mobile-testing test-automation headless kvm github-actions vnc
```

## Docker Hub short description

Android Emulator and Appium for Apple silicon and Linux. Test native Mac AVDs or run Android in Docker with KVM.

## Docker Hub overview

# Android Emulator & Appium

Run Android UI tests through one WebDriver endpoint. On Apple silicon, Docker connects to an ARM64 emulator running on your Mac. On Linux x86-64, Docker runs Android with KVM acceleration.

[Mac launcher](https://github.com/amrsa1/Android-Emulator-image#apple-silicon) · [Linux setup](https://github.com/amrsa1/Android-Emulator-image#linux-kvm) · [Example test](https://github.com/amrsa1/Android-Emulator-image#first-test)

### Apple silicon

Start Docker Desktop and create an ARM64 virtual device in Android Studio. Run the launcher from the repository root, replacing `My_AVD` with a name from the list.

```sh
./macos.sh --list
./macos.sh --headless My_AVD
```

### Linux x86-64

Use a host with `/dev/kvm` and Docker Engine.

```sh
docker run --rm --init --device /dev/kvm --group-add "$(stat -c '%g' /dev/kvm)" \
  -p 127.0.0.1:4723:4723 amrka/android-emulator:latest
```

When Appium reports `READY`, connect to `http://127.0.0.1:4723` with `platformName=Android` and `appium:automationName=UiAutomator2`.

| Tag | Platforms | Device |
| --- | --- | --- |
| `latest`, `nexus6_playstore-latest` | AMD64, ARM64 | Nexus 6 on AMD64. Connect a host device on ARM64. |
| `pixelC_tablet_playstore-latest` | AMD64 | Pixel C tablet |
| `sha-<commit>` | AMD64, ARM64 | Default build for a specific release commit |

[Configuration and troubleshooting](https://github.com/amrsa1/Android-Emulator-image/blob/main/docs/guide.md) · [Source and license](https://github.com/amrsa1/Android-Emulator-image)
