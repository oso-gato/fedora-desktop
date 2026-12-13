#!/usr/bin/env bash
set -euo pipefail
image=ghcr.io/joshyorko/webtop-os@sha256:0aecd1731d59757e9b2ca054dd1b7f1c2dcf65220b89dc02f0a240f48223dc53
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo 'Use rootless Podman on x86-64.' >&2; exit 1; }
if [[ ${1:-} == pull ]]; then exec podman pull "$image"; fi
if podman container exists fedora-desktop; then
    podman start fedora-desktop
else
    devices=()
    for node in /dev/dri/renderD*; do
        if [[ -r $node && -w $node ]]; then
            devices=(--device "$node" --group-add keep-groups)
            break
        fi
    done
    if (( ${#devices[@]} == 0 )); then
        echo 'No usable /dev/dri/renderD* device. This image needs a DRM render node. See README.md.' >&2
        exit 1
    fi
    podman image exists "$image" || podman pull "$image"
    if ! podman secret exists desktop-password; then
        read -rs -p 'New Omarchy web password: ' password
        echo
        [[ -n $password ]] || exit 1
        printf %s "$password" | podman secret create desktop-password -
        unset password
    fi
    podman run -d --name fedora-desktop --shm-size=4g \
        -p 127.0.0.1:3000:3000 -v fedora-desktop-config:/config:Z \
        -e WEBTOP_USER=desktop -e WEBTOP_GIT_NAME=desktop -e WEBTOP_GIT_EMAIL=desktop@localhost \
        -e CUSTOM_USER=desktop --secret desktop-password,type=env,target=PASSWORD \
        --health-cmd 'pgrep -x Hyprland >/dev/null' "${devices[@]}" "$image"
fi
# A responsive Selkies login page can mask a crashing compositor.
for _ in {1..30}; do
    if podman exec fedora-desktop pgrep -x Hyprland >/dev/null; then
        sleep 3
        if podman healthcheck run fedora-desktop >/dev/null; then
            echo 'Hyprland started. Connect to port 3000 through the SSH tunnel.'
            exit 0
        fi
    fi
    sleep 2
done
echo 'Hyprland did not become ready. Check podman logs fedora-desktop.' >&2
podman stop fedora-desktop >/dev/null
exit 1
