FROM eclipse-temurin:25-jdk-noble AS jdk
FROM node:26.15.1-trixie-slim AS tools

LABEL org.opencontainers.image.title="Android Emulator & Appium" \
      org.opencontainers.image.description="Android UI testing with Appium and UiAutomator2. In-container Android Virtual Devices on Apple silicon and Linux with KVM." \
      org.opencontainers.image.source="https://github.com/amrsa1/Android-Emulator-image" \
      org.opencontainers.image.documentation="https://github.com/amrsa1/Android-Emulator-image#readme" \
      org.opencontainers.image.authors="Amr Salem" \
      org.opencontainers.image.licenses="MIT"

SHELL ["/bin/bash", "-eo", "pipefail", "-c"]
ARG TARGETARCH
COPY --from=jdk /opt/java/openjdk /opt/java/openjdk
ENV JAVA_HOME=/opt/java/openjdk \
    ANDROID_HOME=/opt/android \
    ANDROID_SDK_ROOT=/opt/android \
    APPIUM_HOME=/home/node/.appium \
    CONTAINER_ARCH=${TARGETARCH} \
    DOCKER=true
ENV PATH="${JAVA_HOME}/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/emulator:${ANDROID_HOME}/platform-tools:${PATH}"

# Both emulator builds need the graphics libraries, including in headless mode.
RUN case "$TARGETARCH" in \
      amd64) packages="" ;; \
      arm64) packages="adb fastboot aapt apksigner zipalign" ;; \
      *) echo "Unsupported image architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac && \
    apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl fontconfig fonts-dejavu-core fluxbox wmctrl x11-utils x11vnc xauth xterm xvfb \
      unzip libasound2t64 libdbus-glib-1-2 libdrm2 libgbm1 libnss3 libpulse0 libxcursor1 libxkbcommon0 libxkbcommon-x11-0 libxshmfence1 libgl1 libxcomposite1 libxdamage1 libxi6 libxtst6 libxcb-cursor0 $packages && \
    rm -rf /var/lib/apt/lists/* && \
    install -d -o node -g node "$ANDROID_HOME" "$APPIUM_HOME" && \
    if [[ "$TARGETARCH" == arm64 ]]; then \
      ln -s /usr/lib/android-sdk/platform-tools "$ANDROID_HOME/platform-tools"; \
      ln -s /usr/lib/android-sdk/build-tools "$ANDROID_HOME/build-tools"; \
      test -x "$ANDROID_HOME/platform-tools/adb" && test -x "$ANDROID_HOME/build-tools/debian/aapt2"; \
    fi

ARG NPM_VERSION=12.2.3
ARG APPIUM_VERSION=4.1.0
ARG UIAUTOMATOR2_VERSION=10.8.8
RUN npm install -g --no-audit --no-fund "npm@$NPM_VERSION" && \
    npm install -g --no-audit --no-fund "appium@$APPIUM_VERSION" && npm cache clean --force
USER node
ENV HOME=/home/node
RUN appium driver install "uiautomator2@$UIAUTOMATOR2_VERSION" && npm cache clean --force

FROM tools AS sdk-amd64
ARG TARGETARCH
ARG ARCH=x86_64
ARG TARGET=google_apis_playstore
ARG API_LEVEL=37.2
ARG BUILD_TOOLS=37.0.0
ARG ANDROID_CMD=commandlinetools-linux-17093898_latest.zip
ARG ANDROID_CMD_SHA256=c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3
ENV PATH="${ANDROID_HOME}/build-tools/${BUILD_TOOLS}:${PATH}"

# Use the current Android CLI. Discard its downloaded archives in the same layer.
RUN if [[ "$TARGETARCH" == amd64 ]]; then \
      curl -fLsS --retry 3 "https://dl.google.com/android/repository/$ANDROID_CMD" -o /tmp/tools.zip; \
      echo "$ANDROID_CMD_SHA256  /tmp/tools.zip" | sha256sum --check; \
      unzip -q /tmp/tools.zip -d /tmp/sdk; \
      mkdir -p "$ANDROID_HOME/cmdline-tools"; \
      mv /tmp/sdk/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest"; \
      package="system-images;android-${API_LEVEL};${TARGET};${ARCH}"; \
      android --no-metrics --sdk="$ANDROID_HOME" sdk install "platforms;android-$API_LEVEL" "build-tools;$BUILD_TOOLS" platform-tools emulator "$package"; \
      rm -rf /tmp/tools.zip /tmp/sdk "$HOME/.android/cache" "$ANDROID_HOME/.sdk/arch"; \
    fi

# Reuse the downloaded SDK layer when changing device profiles.
ARG EMULATOR_NAME=nexus
ARG EMULATOR_DEVICE="Nexus 6"
ENV EMULATOR_NAME="${EMULATOR_NAME}" DEVICE_NAME="${EMULATOR_DEVICE}"
RUN if [[ "$TARGETARCH" == amd64 ]]; then \
      echo no | avdmanager create avd --name "$EMULATOR_NAME" --device "$DEVICE_NAME" \
          --package "system-images;android-${API_LEVEL};${TARGET};${ARCH}"; \
    fi

# Google does not publish an SDK emulator for Linux ARM64. Pin the community
# build and a compatible Android Open Source Project (AOSP) system image.
FROM tools AS arm64-engine
RUN curl -fsSL --retry 3 \
      "https://github.com/Changqing-JING/android-emulator-aarch64-linux/releases/download/v2.12.0-19097-g85fa07f04ef/sdk-repo-linux_aarch64-emulator-standalone-0.zip" \
      -o /tmp/emulator.zip && \
    echo "67ce4f576687b067d9b36668405b86b9749745d67d31037616aac12c49c63a65  /tmp/emulator.zip" | sha256sum --check && \
    unzip -q /tmp/emulator.zip -d "$ANDROID_HOME" && rm /tmp/emulator.zip
FROM arm64-engine AS sdk-arm64
# AOSP avoids compiling Play Store and Chrome packages on every cold boot.
RUN mkdir -p "$ANDROID_HOME/system-images/android-36/default" && \
    curl -fsSL --retry 3 \
      "https://dl.google.com/android/repository/sys-img/android/arm64-v8a-36_r02.zip" \
      -o /tmp/system.zip && \
    echo "c6194eb8ace128b174ea86b5fbc0c78204147123b3b5ce6d0e3d615a06ad31d1  /tmp/system.zip" | sha256sum --check && \
    unzip -q /tmp/system.zip -d "$ANDROID_HOME/system-images/android-36/default" && rm /tmp/system.zip

# Dependency of the bundled ARM64 Qt libraries.
USER root
RUN apt-get update && apt-get install -y --no-install-recommends libpcre2-16-0 && rm -rf /var/lib/apt/lists/*
USER node
ENV EMULATOR_NAME=android-arm64 GPU_MODE=swiftshader_indirect
RUN mkdir -p "$HOME/.android/avd/android-arm64.avd"
COPY --chown=node:node arm64.ini /home/node/.android/avd/android-arm64.avd/config.ini
RUN printf 'avd.ini.encoding=UTF-8\npath=%s/.android/avd/android-arm64.avd\ntarget=android-36\n' "$HOME" \
      > "$HOME/.android/avd/android-arm64.ini"

FROM sdk-${TARGETARCH} AS android
WORKDIR /
COPY --chmod=755 script_utils.sh start_*.sh healthcheck.sh verify_boot.sh /
ENV EMU=./start_emu.sh EMU_HEADLESS=./start_emu_headless.sh EMU_AUTO=./start_android.sh \
    VNC=./start_vnc.sh APPIUM=./start_appium.sh APPIUM_PORT=4723
EXPOSE 4723 5900
HEALTHCHECK --interval=10s --timeout=18s --start-period=1200s --retries=3 CMD ["/healthcheck.sh"]
CMD ["/start_android.sh"]
