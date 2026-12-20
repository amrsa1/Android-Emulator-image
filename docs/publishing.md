# Release checklist

Build from source until a release is published. The following descriptions are for a release that includes the ARM64 emulator. A Git push alone does not publish an image or change public listings.

1. Run the [test suite](guide.md#testing-and-ci) on both architectures. Record the Mac model, macOS version, cold boot duration and `./macos.sh verify` output. Test the ARM64 SHA-256 pins against the upstream archives before changing them.
2. Review the licenses and redistribution terms for all bundled binaries and system images. The repository's MIT license covers the project code.
3. After merge, configure `DOCKER_USERNAME` and `DOCKER_PASSWORD`, then run **Android image** on `main` with **publish** selected when ready to release.
4. Check the registry with `docker buildx imagetools inspect amrka/android-emulator:latest`. Update the listings only after verifying the published manifests.

## GitHub About

Android Emulator in Docker for Apple silicon and Linux. Run Android 16 ARM64 or Android 17 x86-64 with KVM, ADB, Appium and UiAutomator2.

[Docker Hub](https://hub.docker.com/r/amrka/android-emulator)

## Topics

```text
android-emulator docker appium apple-silicon android-testing
uiautomator2 android-sdk arm64 macos docker-compose adb
mobile-testing test-automation headless kvm github-actions lima vnc
```

## Docker Hub description

Run Android Emulator in Docker on Apple silicon and Linux with KVM, Appium, UiAutomator2 and optional VNC access.

## Docker Hub overview

Boot a clean Android device for automated UI tests. The emulator process, virtual device, ADB and Appium run together in a non-root container. WebDriver listens on `http://127.0.0.1:4723` with the commands below.

**Apple silicon** · On M3 and later with macOS 15+, install Lima and the Docker CLI with Compose. Clone the [repository](https://github.com/amrsa1/Android-Emulator-image) and run `./macos.sh up`. The launcher builds from source in its own KVM-enabled Linux VM. For an interactive desktop, start with `./macos.sh vnc` instead and connect a VNC viewer to `127.0.0.1:5900`. Check `./macos.sh verify` and finish with `./macos.sh down`. The community ARM64 emulator uses Android 16 AOSP without Google Play.

**Linux** · Run this on a native KVM host.

```sh
docker run --rm --init --device /dev/kvm --group-add "$(stat -c '%g' /dev/kvm)" \
  -p 127.0.0.1:4723:4723 amrka/android-emulator:latest
```

| Tag | Platforms | Android profile |
| --- | --- | --- |
| `latest`, `sha-<commit>` | AMD64, ARM64 | Nexus 6 Google Play on AMD64, Android 16 AOSP on ARM64 |
| `nexus6_playstore-latest` | AMD64 | Nexus 6 |
| `pixelC_tablet_playstore-latest` | AMD64 | Pixel C tablet |

[Quick start](https://github.com/amrsa1/Android-Emulator-image#apple-silicon) · [First test](https://github.com/amrsa1/Android-Emulator-image#first-test) · [Troubleshooting](https://github.com/amrsa1/Android-Emulator-image/blob/main/docs/guide.md#troubleshooting)
