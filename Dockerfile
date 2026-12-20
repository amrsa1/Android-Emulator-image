FROM eclipse-temurin:25-jdk-noble AS jdk
FROM node:26.15.1-trixie-slim AS tools

LABEL org.opencontainers.image.title="Android Emulator & Appium" \
      org.opencontainers.image.description="Android UI testing with Appium and UiAutomator2. Native macOS emulator bridge for Apple silicon and KVM emulation on Linux x86-64." \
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

# Use distribution packages for native ARM binaries. Google's Linux emulator is x86-64.
RUN case "$TARGETARCH" in \
      amd64) packages="unzip libasound2t64 libdbus-glib-1-2 libdrm2 libgbm1 libnss3 libpulse0 libxcursor1 libxkbcommon0 libxkbcommon-x11-0 libxshmfence1 libgl1 libxcomposite1 libxdamage1 libxi6 libxtst6 libxcb-cursor0" ;; \
      arm64) packages="adb fastboot aapt apksigner zipalign" ;; \
      *) echo "Unsupported image architecture: $TARGETARCH" >&2; exit 1 ;; \
    esac && \
    apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates curl fontconfig fonts-dejavu-core fluxbox wmctrl x11-utils x11vnc xauth xterm xvfb $packages && \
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

FROM tools AS android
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

WORKDIR /
COPY --chmod=755 script_utils.sh start_*.sh healthcheck.sh /
ENV EMU=./start_emu.sh EMU_HEADLESS=./start_emu_headless.sh EMU_AUTO=./start_android.sh \
    VNC=./start_vnc.sh APPIUM=./start_appium.sh APPIUM_PORT=4723
EXPOSE 4723 5900
HEALTHCHECK --interval=10s --timeout=6s --start-period=60s --retries=3 CMD ["/healthcheck.sh"]
CMD ["/start_android.sh"]
