ARG WEBTOP=ghcr.io/joshyorko/webtop-os@sha256:0aecd1731d59757e9b2ca054dd1b7f1c2dcf65220b89dc02f0a240f48223dc53
FROM ${WEBTOP} AS builder
ARG JOBS=2
COPY cpu/ /src/
RUN bash /src/build.sh
COPY upgrade46/ /upgrade46/
RUN bash /upgrade46/prepare.sh /overlay

FROM ${WEBTOP}
LABEL io.fedora-desktop.session="4.6.1-cpu"
COPY --from=builder /bundle/Hyprland /usr/local/bin/Hyprland
COPY --from=builder /bundle/libaquamarine.so.14 /opt/cpu/lib/libaquamarine.so.14
COPY cpu/licenses/ /usr/share/licenses/omarchy-cpu/
RUN --mount=from=builder,source=/overlay,target=/overlay,ro \
    --mount=type=bind,source=upgrade46,target=/upgrade46,ro bash /upgrade46/install.sh
COPY --chmod=0755 desktop-check /usr/local/bin/desktop-check
ENV LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe LP_NUM_THREADS=3 AQ_NO_MODIFIERS=1 \
    OMARCHY_MODE=1280x720@30 OMARCHY_SCALE=1 OMARCHY_GDK_SCALE=1 START_DOCKER=false
RUN test "$(command -v Hyprland)" = /usr/local/bin/Hyprland && \
    ldd /usr/local/bin/Hyprland | grep '=> /opt/cpu/lib/libaquamarine.so.14' && \
    omarchy-hw-software-rendering --print | grep '^llvmpipe'
