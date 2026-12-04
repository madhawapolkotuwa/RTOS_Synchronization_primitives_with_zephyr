# syntax=docker/dockerfile:1
#
# Zephyr build and flash environment for the RTOS_Synchronization_primitives
# tutorials. Default target: STM32F769I-DISCO (Arm Cortex-M7, on-board ST-LINK).
#
# Normally built through compose.yaml (`docker compose build`), which passes
# the build arguments below. See docker/Readme.md for the full guide.

ARG UBUNTU_VERSION=24.04
FROM ubuntu:${UBUNTU_VERSION}

#------------------------------------------------------------------------------
# Pinned versions. Change them together and rebuild every tutorial afterwards.
#   ZEPHYR_REVISION    commit or tag of zephyrproject-rtos/zephyr.
#                      26603cefaf41 (v3.7.0-5523, "3.7.99") is the tree the
#                      tutorials were written and built against.
#   ZEPHYR_SDK_VERSION Zephyr SDK release that matches ZEPHYR_REVISION.
#   WEST_VERSION       west meta-tool (needs >= 1.1 for manifest.project-filter).
ARG ZEPHYR_REVISION=26603cefaf41298c417f2eee834ed40d9ab35d3a
ARG ZEPHYR_SDK_VERSION=0.16.8
ARG WEST_VERSION=1.3.0

#------------------------------------------------------------------------------
# Board family. These are the only image-level values a board change can touch
# (see "Adapting to another board" in docker/Readme.md).
#   ZEPHYR_TOOLCHAINS  SDK toolchains to install. arm-zephyr-eabi covers every
#                      Arm Cortex-M board (all STM32, nRF, NXP, RP2040, ...).
#   ZEPHYR_MODULES     west projects (HALs) to fetch, space separated.
#   FLASH_RUNNER       default `west flash` runner baked into the west config.
#                      Empty = keep each board's own default.
#   DEFAULT_BOARD      value of $BOARD when nothing overrides it.
ARG ZEPHYR_TOOLCHAINS="arm-zephyr-eabi"
ARG ZEPHYR_MODULES="cmsis hal_stm32"
ARG FLASH_RUNNER=openocd
ARG DEFAULT_BOARD=stm32f769i_disco

# Unprivileged user. Its UID/GID are only defaults: at start-up the entrypoint
# renumbers it to the owner of the mounted repository (docker/entrypoint.sh).
ARG USERNAME=zephyr
ARG USER_UID=1000
ARG USER_GID=1000

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

#------------------------------------------------------------------------------
# 1. Host packages: Zephyr's documented Ubuntu dependencies, minus the GUI and
#    32-bit (native_sim) pieces, plus libusb/usbutils for the ST-LINK.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        ca-certificates git wget xz-utils file make gcc g++ \
        cmake ninja-build gperf ccache dfu-util device-tree-compiler \
        python3 python3-dev python3-venv python3-pip libmagic1 \
        libusb-1.0-0 usbutils \
 && rm -rf /var/lib/apt/lists/*

#------------------------------------------------------------------------------
# 2. User. Ubuntu 24.04 ships a default "ubuntu" user on UID 1000; remove it so
#    the tutorial user can take that UID.
RUN userdel -r ubuntu 2>/dev/null || true \
 && groupadd --gid "${USER_GID}" "${USERNAME}" \
 && useradd --uid "${USER_UID}" --gid "${USER_GID}" --create-home --shell /bin/bash "${USERNAME}" \
 && mkdir -p "/home/${USERNAME}/.cache" \
 && chown -R "${USER_UID}:${USER_GID}" "/home/${USERNAME}" \
 # The repo is bind-mounted with the host's ownership; let git read it anyway
 # (Zephyr runs `git describe` on the app and on the Zephyr tree).
 && git config --system --add safe.directory '*'

#------------------------------------------------------------------------------
# 3. Python: one venv for west and Zephyr's scripts, so pip never touches the
#    system Python (PEP 668).
ENV VIRTUAL_ENV=/opt/venv
ENV PATH=${VIRTUAL_ENV}/bin:${PATH}
RUN python3 -m venv "${VIRTUAL_ENV}" \
 && pip install --no-cache-dir "west==${WEST_VERSION}"

#------------------------------------------------------------------------------
# 4. West workspace in /opt/zephyrproject, baked into the image (read-only for
#    learners). Shallow fetch of the exact Zephyr revision, then only the
#    modules named in ZEPHYR_MODULES (project-filter), also shallow.
WORKDIR /opt/zephyrproject
RUN git init -q zephyr \
 && git -C zephyr remote add origin https://github.com/zephyrproject-rtos/zephyr \
 && git -C zephyr fetch -q --depth 1 origin "${ZEPHYR_REVISION}" \
 && git -C zephyr checkout -q FETCH_HEAD \
 && west init -l zephyr \
 && filter="-.*$(printf ',+%s' ${ZEPHYR_MODULES})" \
 && west config manifest.project-filter -- "${filter}" \
 && west update --narrow --fetch-opt=--depth=1 \
 # Recorded now so west never has to write this root-owned config at run time.
 && west config zephyr.base zephyr \
 && if [ -n "${FLASH_RUNNER}" ]; then \
        west config build.cmake-args -- "-DBOARD_FLASH_RUNNER=${FLASH_RUNNER}"; \
    fi \
 && pip install --no-cache-dir \
        -r zephyr/scripts/requirements-base.txt \
        -r zephyr/scripts/requirements-run-test.txt \
 && west list

#------------------------------------------------------------------------------
# 5. Zephyr SDK (minimal bundle + selected toolchains + host tools). The host
#    tools provide OpenOCD (flash/debug through the ST-LINK) and QEMU.
#    The download is checked against the release's sha256.sum.
WORKDIR /opt
RUN arch="$(uname -m)" \
 && base="https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v${ZEPHYR_SDK_VERSION}" \
 && tarball="zephyr-sdk-${ZEPHYR_SDK_VERSION}_linux-${arch}_minimal.tar.xz" \
 && wget -q "${base}/${tarball}" "${base}/sha256.sum" \
 && grep " ${tarball}\$" sha256.sum | sha256sum --check - \
 && tar xf "${tarball}" \
 && rm "${tarball}" sha256.sum \
 && cd "zephyr-sdk-${ZEPHYR_SDK_VERSION}" \
 && ./setup.sh $(printf -- '-t %s ' ${ZEPHYR_TOOLCHAINS}) -h

#------------------------------------------------------------------------------
# 6. Runtime environment.
#    BOARD is read by Zephyr's CMake when `west build` gets no -b option.
#    APP_ROOT is where compose.yaml mounts this repository. That path keeps the
#    `west build ... apps/RTOS_Synchronization_primitives/...` commands in the
#    tutorial READMEs valid when run from /workspace.
ENV ZEPHYR_BASE=/opt/zephyrproject/zephyr \
    ZEPHYR_TOOLCHAIN_VARIANT=zephyr \
    ZEPHYR_SDK_INSTALL_DIR=/opt/zephyr-sdk-${ZEPHYR_SDK_VERSION} \
    BOARD=${DEFAULT_BOARD} \
    APP_ROOT=/workspace/apps/RTOS_Synchronization_primitives \
    CCACHE_DIR=/home/${USERNAME}/.cache/ccache

RUN mkdir -p "${APP_ROOT}" && chown -R "${USER_UID}:${USER_GID}" /workspace

# The container starts as root only long enough for the entrypoint to pick the
# right user; the shell and every build then run unprivileged.
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod 0755 /usr/local/bin/entrypoint.sh
WORKDIR ${APP_ROOT}
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["bash"]
