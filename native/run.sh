#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
action=${1:-start}
if [[ $action == profile && $# == 2 && $2 =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$ ]]; then
    exec sed "s/^full address:s:.*/full address:s:$2:3389/" clients/omarchy-resize.rdp
fi
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo "Use rootless Podman on x86-64." >&2; exit 1; }
pod=omarchy-native
desktop=fedora-desktop
proxy=omarchy-guacd
gateway=omarchy-web
rdp_secret=omarchy-resize-rdp
web_secret=omarchy-resize-mapping
image=localhost/fedora-desktop:4.6.1-rdp-0.1.10
guacd=docker.io/guacamole/guacd:1.6.0@sha256:f39258e35244b6bf79bc6ac4e60eee176aea6f6a5adb13e8c3090e48df8ae515
web=localhost/fedora-desktop-web:1.6.0-fit2
web_port=8080
rdp_port=3389
home=(-v "omarchy-native-home:/home/desktop:Z,U")

check_mapping() {
    # Cover alpm (979) through the desktop and gateway (1000 and 1001).
    # Rootless engines can split this interval across several map entries.
    if ! podman unshare awk '
        BEGIN { first = 979; last = 1001 }
        {
            for (id = first; id <= last; id++)
                if ($1 <= id && id < $1 + $3) mapped[FILENAME, id] = 1
        }
        END { exit(length(mapped) != 2 * (last - first + 1)) }
    ' /proc/self/uid_map /proc/self/gid_map; then
        echo "Rootless Podman needs subordinate UID and GID ranges for the Arch and Guacamole users." >&2
        exit 1
    fi
}
# Hash the actual build inputs. A changed recipe cannot accidentally trial
# a previously tagged image or start a new pod from an older checkout.
recipe=$(sha256sum .containerignore Containerfile ./*.patch compile.sh desktop-check fetch-rdp.sh \
    quickshell.sh session.sh sources.sh viewport/{Containerfile,guac-manifest.json,viewport.js} |
    sha256sum | cut -d' ' -f1)
current() {
    [[ $(podman image inspect --format '{{ index .Labels "io.fedora-desktop.recipe" }}' "$1" 2>/dev/null) == "$recipe" ]]
}
build() {
    podman build --force-rm --label "io.fedora-desktop.recipe=$recipe" --build-arg "JOBS=${JOBS:-2}" -t "$image" .
    podman build --force-rm --label "io.fedora-desktop.recipe=$recipe" -t "$web" viewport/
}
health() {
    local url=http://127.0.0.1:$web_port/guacamole/
    podman exec "$desktop" /usr/local/bin/desktop-check || return 1
    curl --noproxy '*' -fsS --max-time 10 "$url" -o /dev/null || return 1
    curl --noproxy '*' -fsS --max-time 10 "${url}app.js" |
        grep -F 'Guacamole.Client = new Proxy(Guacamole.Client' >/dev/null || return 1
    podman container inspect --format 'Image {{.Image}}' "$desktop" || return 1
    echo "Guacamole and viewport extension ready"
}
ready() {
    local report end=$((SECONDS + 120))
    while (( SECONDS < end )); do
        if report=$(health 2>&1); then
            printf '%s\n' "$report"
            return
        fi
        sleep 2
    done
    echo "Desktop startup timed out. Check logs for $desktop, $proxy and $gateway." >&2
    health
}
random_hex() { od -An -N20 -tx1 /dev/urandom | tr -d ' \n'; }
case $action in
    build) check_mapping; build; exit ;;
    stop) exec podman pod stop "$pod" ;;
    check) health; exit ;;
    start) check_mapping ;;
    trial)
        check_mapping
        # Distinct resources, random loopback ports, no access to the user's home.
        pod=omarchy-test-$(random_hex)
        desktop=$pod-desktop proxy=$pod-guacd gateway=$pod-web
        rdp_secret=$pod-password web_secret=$pod-mapping
        web_port='' rdp_port=''
        home=(--tmpfs "/home/desktop:rw,mode=0700,U,size=256m")
        ;;
    *) echo 'Usage: ./run.sh [build|trial|start|check|stop|profile HOST]' >&2; exit 2 ;;
esac

if podman pod exists "$pod"; then
    if [[ $action == trial ]] || ! podman secret exists "$web_secret" ||
        ! podman secret exists "$rdp_secret" ||
        [[ $(podman pod inspect --format '{{ index .Labels "io.fedora-desktop.recipe" }}' "$pod") != "$recipe" ]]; then
        echo "Existing pod uses another profile. Follow the upgrade steps in native/README.md." >&2
        exit 1
    fi
    podman pod start "$pod"
    ready
    exit
fi
if podman container exists "$desktop"; then
    echo "Desktop container already exists. See native/README.md before switching." >&2
    exit 1
fi
if ! current "$image" || ! current "$web"; then build; fi
# Resolve tags once so a concurrent build cannot change which pair is used.
desktop_id=$(podman image inspect --format '{{.ID}}' "$image")
web_id=$(podman image inspect --format '{{.ID}}' "$web")
if ! current "$desktop_id" || ! current "$web_id"; then echo "Image changed during startup. Retry." >&2; exit 1; fi
podman image exists "$guacd" || podman pull "$guacd"

created=''
new_secrets=()
cleanup() {
    local code=$?
    trap - EXIT
    if [[ -n $created ]]; then
        podman pod rm -f "$created" >/dev/null || code=1
    fi
    for name in "${new_secrets[@]}"; do
        podman secret rm "$name" >/dev/null || code=1
    done
    exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
if ! podman secret exists "$rdp_secret" && ! podman secret exists "$web_secret"; then
    [[ $action == trial || -t 1 ]] || { echo 'First start needs a terminal to display credentials.' >&2; exit 1; }
    rdp_password=$(random_hex)
    web_password=$(random_hex)
    printf '%s\n' "$rdp_password" | podman secret create "$rdp_secret" - >/dev/null
    new_secrets+=("$rdp_secret")
    printf '%s\n' "$web_password" "$rdp_password" | bash mapping.sh | podman secret create "$web_secret" - >/dev/null
    new_secrets+=("$web_secret")
    if [[ $action == start ]]; then
        printf 'Save these once for user omarchy.\nRDP  %s\nWeb  %s\n' "$rdp_password" "$web_password"
        new_secrets=()
        unset web_password
    fi
    unset rdp_password
elif [[ $action == trial ]] || ! podman secret exists "$rdp_secret" || ! podman secret exists "$web_secret"; then
    echo 'Incomplete or unexpected secret pair. See credential rotation in native/README.md.' >&2
    exit 1
fi

created=$(podman pod create --label "io.fedora-desktop.recipe=$recipe" --shm-size=1g --name "$pod" -p "127.0.0.1:$rdp_port:3389" -p "127.0.0.1:$web_port:8080")
common=(--pod "$created" --cap-drop=all --security-opt=no-new-privileges)
# dbus-run-session needs a signal-forwarding PID 1 for pod stop and trial cleanup.
podman create "${common[@]}" --name "$desktop" --init -e RDP_BIND=0.0.0.0:3389 --read-only \
    --tmpfs /run/desktop:rw,mode=0700,U "${home[@]}" \
    --secret "$rdp_secret,target=rdp-password,uid=1000,mode=0400" "$desktop_id" >/dev/null
podman create "${common[@]}" --name "$proxy" --entrypoint /opt/guacamole/sbin/guacd \
    "$guacd" -f -b 127.0.0.1 -L info >/dev/null
podman create "${common[@]}" --name "$gateway" -e GUACD_HOSTNAME=127.0.0.1 \
    -e GUACAMOLE_HOME=/etc/guacamole \
    --secret "$web_secret,target=/etc/guacamole/user-mapping.xml,uid=1001,mode=0400" "$web_id" >/dev/null
podman pod start "$created"
if [[ $action == trial ]]; then
    infra=$(podman pod inspect --format '{{.InfraContainerID}}' "$created")
    binding=$(podman port "$infra" 8080/tcp)
    [[ $binding =~ ^127\.0\.0\.1:([0-9]+)$ ]] || { echo "Expected a private web port." >&2; exit 1; }
    web_port=${BASH_REMATCH[1]}
    ready
    printf 'Recipe %s\nGateway %s\n' "$recipe" "$web_id"
    # Even an open tunnel with no further graphics must release the trial
    # pod and secrets. Bound the whole probe as well as individual reads.
    printf '%s\n' "$web_password" | timeout --kill-after=5s 180s python3 trial.py "$web_port" "$desktop"
else
    # Keep the completed pod for troubleshooting if readiness fails.
    trap - EXIT
    ready
    echo "Connect through the private forwards in native/README.md."
fi
