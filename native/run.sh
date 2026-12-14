#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo "Use rootless Podman on x86-64." >&2; exit 1; }
pod=omarchy-native
image=localhost/fedora-desktop:4.6.1-rdp-0.1.10
guacd=docker.io/guacamole/guacd:1.6.0@sha256:f39258e35244b6bf79bc6ac4e60eee176aea6f6a5adb13e8c3090e48df8ae515
web=localhost/fedora-desktop-web:1.6.0-fit
check_mapping() {
    # Arch downloads as alpm (979), the desktop and gateway use 1000 and 1001.
    if ! podman unshare awk '
        { if ($1<=979 && $1+$3>1001) mapped[FILENAME]=1 }
        END { exit(length(mapped)!=2) }
    ' /proc/self/uid_map /proc/self/gid_map; then
        echo "Rootless Podman needs subordinate UID and GID ranges for the Arch and Guacamole users." >&2
        exit 1
    fi
}
build() {
    podman build --force-rm --build-arg "JOBS=${JOBS:-2}" -t "$image" .
    podman build --force-rm -t "$web" viewport/
}
case ${1:-start} in
    build) check_mapping; build; exit ;;
    stop) exec podman pod stop "$pod" ;;
    check)
        podman exec fedora-desktop /usr/local/bin/desktop-check
        curl -fsS --max-time 10 http://127.0.0.1:8080/guacamole/ -o /dev/null
        curl -fsS --max-time 10 http://127.0.0.1:8080/guacamole/app.js |
            grep -F 'Guacamole.Client = new Proxy(Guacamole.Client' >/dev/null || {
                echo "Guacamole viewport extension unavailable." >&2
                exit 1
            }
        echo "Guacamole and viewport extension ready"
        exit ;;
    start) check_mapping ;;
    *) echo 'Usage: ./run.sh [build|start|check|stop]' >&2; exit 2 ;;
esac
if podman pod exists "$pod"; then
    if ! podman secret exists omarchy-resize-mapping ||
        [[ $(podman container inspect --format '{{.ImageName}}' fedora-desktop) != "$image" ]]; then
        echo "Existing pod uses the previous profile. Follow the upgrade steps in native/README.md." >&2
        exit 1
    fi
    exec podman pod start "$pod"
fi
if podman container exists fedora-desktop; then
    echo "fedora-desktop already exists. See native/README.md before switching." >&2
    exit 1
fi
if ! podman image exists "$image" || ! podman image exists "$web"; then
    build
fi
podman image exists "$guacd" || podman pull "$guacd"

# A secret pair belongs to this profile. Never put either password in argv.
if ! podman secret exists omarchy-resize-rdp && ! podman secret exists omarchy-resize-mapping; then
    [[ -t 1 ]] || { echo 'First start needs a terminal to display credentials.' >&2; exit 1; }
    rdp_password=$(od -An -N20 -tx1 /dev/urandom | tr -d ' \n')
    web_password=$(od -An -N20 -tx1 /dev/urandom | tr -d ' \n')
    printf 'Save these once for user omarchy.\nRDP  %s\nWeb  %s\n' "$rdp_password" "$web_password"
    printf '%s\n' "$rdp_password" | podman secret create omarchy-resize-rdp -
    printf '%s\n' "$web_password" "$rdp_password" | bash mapping.sh | podman secret create omarchy-resize-mapping -
    unset rdp_password web_password
fi
if ! podman secret exists omarchy-resize-rdp || ! podman secret exists omarchy-resize-mapping; then
    echo 'Incomplete secret pair. See credential rotation in README.md.' >&2
    exit 1
fi
podman pod create --shm-size=1g --name "$pod" -p 127.0.0.1:3389:3389 -p 127.0.0.1:8080:8080
# Roll back only a pod just created here if installation fails. Keep the named home.
trap 'podman pod rm -f "$pod" >/dev/null' ERR
podman create --pod "$pod" --name fedora-desktop -e RDP_BIND=0.0.0.0:3389 --cap-drop=all --security-opt=no-new-privileges \
    --tmpfs /run/desktop:rw,mode=0700,uid=1000,gid=1000 \
    -v omarchy-native-home:/home/desktop:Z,U \
    --secret omarchy-resize-rdp,target=rdp-password,uid=1000,mode=0400 "$image"
podman create --pod "$pod" --name omarchy-guacd --entrypoint /opt/guacamole/sbin/guacd \
    "$guacd" -f -b 127.0.0.1 -L info
podman create --pod "$pod" --name omarchy-web -e GUACD_HOSTNAME=127.0.0.1 \
    -e GUACAMOLE_HOME=/etc/guacamole \
    --secret omarchy-resize-mapping,target=/etc/guacamole/user-mapping.xml,uid=1001,mode=0400 "$web"
podman pod start "$pod"
trap - ERR
echo "After startup, run ./run.sh check and connect through the SSH forwards in README.md."
