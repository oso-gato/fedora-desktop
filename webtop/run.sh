#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo 'Use rootless Podman on x86-64.' >&2; exit 1; }
name=fedora-desktop
image=localhost/fedora-desktop:4.6.1-cpu
build() {
    podman build --force-rm --layers=false --build-arg "JOBS=${JOBS:-2}" -t "$image" .
}
case ${1:-} in
    pull) exec podman pull "$(sed -n 's/^ARG WEBTOP=//p' Containerfile)" ;;
    build) build; exit ;;
    check) exec podman exec "$name" /usr/local/bin/desktop-check ;;
    '') ;;
    *) echo 'Usage: ./run.sh webtop [pull|build|check]' >&2; exit 2 ;;
esac
if podman container exists "$name"; then
    [[ $(podman inspect --format '{{ index .Config.Labels "io.fedora-desktop.session" }}' "$name") == 4.6.1-cpu ]] ||
        { echo "An earlier desktop exists. Follow the upgrade instructions." >&2; exit 1; }
    podman start "$name"
else
    podman image exists "$image" || build
    if ! podman secret exists desktop-password; then
        read -rs -p 'New Omarchy web password: ' password
        echo
        [[ -n $password ]] || exit 1
        printf %s "$password" | podman secret create desktop-password -
        unset password
    fi
    podman run -d --name "$name" --shm-size=2g \
        -p 127.0.0.1:3000:3000 -v fedora-desktop-config:/config:Z \
        -e WEBTOP_USER=desktop -e WEBTOP_GIT_NAME=desktop -e WEBTOP_GIT_EMAIL=desktop@localhost \
        -e CUSTOM_USER=desktop --secret desktop-password,type=env,target=PASSWORD \
        --health-cmd /usr/local/bin/desktop-check --health-start-period=90s --health-interval=60s "$image"
fi
for _ in {1..45}; do
    if podman exec "$name" /usr/local/bin/desktop-check >/dev/null 2>&1; then
        sleep 3
        podman exec "$name" /usr/local/bin/desktop-check
        podman inspect --format 'Image {{.Image}}' "$name"
        echo 'Connect through the SSH tunnel on port 3000.'
        exit 0
    fi
    sleep 2
done
echo 'Desktop did not become ready. Inspect podman logs fedora-desktop.' >&2
podman exec "$name" /usr/local/bin/desktop-check || true
exit 1
