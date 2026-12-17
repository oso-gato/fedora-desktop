#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
action=${1:-start}
if [[ $action == profile && $# == 2 && $2 =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$ ]]; then
    exec sed "s/^full address:s:.*/full address:s:$2:3389/" clients/omarchy-resize.rdp
fi
usage() { echo 'Usage: ./run.sh [build|trial|start|check|stop|profile HOST]' >&2; exit 2; }
(( $# <= 1 )) || usage
[[ $(uname -m) == x86_64 && $EUID != 0 ]] || { echo "Use rootless Podman on x86-64." >&2; exit 1; }
pod=omarchy-native
desktop=fedora-desktop
proxy=omarchy-guacd
gateway=omarchy-web
rdp_secret=omarchy-resize-rdp
web_secret=omarchy-resize-mapping
image=localhost/fedora-desktop:4.6.1-rdp-0.1.10
# Apache Guacamole 1.6.0. Use digest-only references with Podman.
guacd=docker.io/guacamole/guacd@sha256:f39258e35244b6bf79bc6ac4e60eee176aea6f6a5adb13e8c3090e48df8ae515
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
# A launcher change can require new containers without a new image build.
runtime=$(sha256sum run.sh mapping.sh | sha256sum | cut -d' ' -f1)
mapping=$(sha256sum mapping.sh | cut -d' ' -f1)
managed_pod() {
    local record
    record=$(podman pod inspect --format '{{.ID}} {{index .Labels "io.fedora-desktop.recipe"}} {{index .Labels "io.fedora-desktop.runtime"}}' "$pod")
    read -r instance built launched <<< "$record"
    [[ $instance =~ ^[0-9a-f]{64}$ && $built =~ ^[0-9a-f]{64}$ ]] || {
        echo "Cannot verify ownership of $pod. Inspect it with podman pod inspect before continuing." >&2
        exit 1
    }
}
check_secrets() {
    local rdp_id linked
    rdp_id=$(podman secret inspect --format '{{.ID}}' "$rdp_secret")
    linked=$(podman secret inspect --format '{{index .Spec.Labels "io.fedora-desktop.mapping"}}' "$web_secret")
    # The original resizable profile shipped without secret labels.
    if [[ -z $linked && $mapping == 9443114b7cb0627bd4692bf12ce8eeaa9eba1438a005bfa053233585cfbdfa24 ]]; then
        return
    fi
    [[ $linked == "$mapping-$rdp_id" ]] || {
        echo "Guacamole mapping or RDP secret changed. See credential rotation in native/README.md." >&2
        exit 1
    }
}
current() {
    [[ $(podman image inspect --format '{{ index .Labels "io.fedora-desktop.recipe" }}' "$1" 2>/dev/null) == "$recipe" ]]
}
build() {
    podman build --force-rm --label "io.fedora-desktop.recipe=$recipe" --build-arg "JOBS=${JOBS:-2}" -t "$image" .
    podman build --force-rm --label "io.fedora-desktop.recipe=$recipe" -t "$web" viewport/
}
health() {
    local url=http://127.0.0.1:$web_port/guacamole/
    timeout --kill-after=5s 20s podman exec "$desktop" /usr/local/bin/desktop-check || return 1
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
    stop) managed_pod; exec podman pod stop "$instance" ;;
    check) ;;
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
    *) usage ;;
esac

if podman pod exists "$pod"; then
    [[ $action != trial ]] || { echo "Trial pod already exists. Retry." >&2; exit 1; }
    managed_pod
    if [[ $built != "$recipe" || $launched != "$runtime" ]]; then
        echo "Existing pod uses another build or launch profile. Follow the upgrade steps in native/README.md." >&2
        exit 1
    fi
    members=$(podman pod inspect --format '{{range .Containers}}{{println .Name}}{{end}}' "$instance")
    for name in "$desktop" "$proxy" "$gateway"; do
        if ! grep -Fxq "$name" <<< "$members"; then
            echo "Incomplete pod. Missing $name. See recovery in native/README.md." >&2
            exit 1
        fi
    done
    check_secrets
    if [[ $action == check ]]; then health; exit; fi
    podman pod start "$instance"
    ready
    exit
fi
[[ $action != check ]] || { echo "No $pod pod to check." >&2; exit 1; }
for name in "$desktop" "$proxy" "$gateway"; do
    if podman container exists "$name"; then
        echo "Container $name already exists. See native/README.md before switching." >&2
        exit 1
    fi
done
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
    # Validate the complete XML before handing either secret to Podman.
    xml=$(printf '%s\n' "$web_password" "$rdp_password" | bash mapping.sh)
    rdp_id=$(printf '%s\n' "$rdp_password" | podman secret create "$rdp_secret" -)
    new_secrets+=("$rdp_id")
    web_id_secret=$(printf '%s\n' "$xml" | podman secret create --label "io.fedora-desktop.mapping=$mapping-$rdp_id" "$web_secret" -)
    new_secrets+=("$web_id_secret")
    unset xml
elif [[ $action == trial ]] || ! podman secret exists "$rdp_secret" || ! podman secret exists "$web_secret"; then
    echo 'Incomplete or unexpected secret pair. See credential rotation in native/README.md.' >&2
    exit 1
else
    check_secrets
fi

pod_id=$(podman pod create --label "io.fedora-desktop.recipe=$recipe" --label "io.fedora-desktop.runtime=$runtime" \
    --shm-size=1g --name "$pod" -p "127.0.0.1:$rdp_port:3389" -p "127.0.0.1:$web_port:8080")
created=$pod_id
common=(--pod "$created" --cap-drop=all --security-opt=no-new-privileges)
# dbus-run-session needs a signal-forwarding PID 1 for pod stop and trial cleanup.
podman create "${common[@]}" --name "$desktop" --init -e RDP_BIND=0.0.0.0:3389 --read-only \
    --tmpfs /tmp:rw,mode=1777 --tmpfs /var/tmp:rw,mode=1777 \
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
    printf 'Recipe %s\nLaunch %s\nGateway %s\n' "$recipe" "$runtime" "$web_id"
    # Even an open tunnel with no further graphics must release the trial
    # pod and secrets. Bound the whole probe as well as individual reads.
    interpreter=python3
    if [[ -x /usr/local/libexec/codex-coreos/python3 ]]; then
        interpreter=/usr/local/libexec/codex-coreos/python3
    fi
    printf '%s\n' "$web_password" | timeout --kill-after=5s 180s "$interpreter" trial.py "$web_port" "$desktop"
else
    if (( ${#new_secrets[@]} )); then
        printf 'Save these once for user omarchy.\nRDP  %s\nWeb  %s\n' "$rdp_password" "$web_password"
        unset rdp_password web_password
    fi
    # Keep the completed pod for troubleshooting if readiness fails.
    trap - EXIT
    ready
    echo "Connect through the private forwards in native/README.md."
fi
