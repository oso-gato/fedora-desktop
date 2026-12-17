# Omarchy on a CPU-only Fedora VPS

Run one Omarchy 4.6.1 Wayland desktop with a native RDP connection and a
browser connection. One client controls it at a time. Leave
an editor open on the Mac, disconnect, and reconnect from the iPad to the
same running process. Stopping the pod ends that session. The persistent
home volume preserves saved files and settings. When switching straight back
after a takeover, [wait six seconds](native/ENGINES.md#switching-devices).

The default build uses the [Omarchy source](https://github.com/omacom/omarchy/tree/9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c),
patched Hyprland and Aquamarine, Mesa llvmpipe and hypr-rdp 0.1.10.
It needs no GPU, display device, Portainer, Webtop or host GUI.

| Client | Path to the same desktop |
|---|---|
| Windows App | RDP → hypr-rdp → Hyprland |
| Safari or another browser | HTTPS or SSH forward → Guacamole → guacd with the FreeRDP libraries → hypr-rdp → Hyprland |

Use the browser for a freeform window or when a mobile RDP app scales a fixed
desktop. Direct RDP avoids the browser gateway. The server requests software
H.264 AVC420 at up to 30 fps. Each client negotiates its own graphics
capabilities. The browser receives Guacamole drawing instructions.

## Try it privately

Finish [Fedora Bootstrap](https://github.com/oso-gato/fedora-bootstrap#readme)
on an x86-64 VPS. Run these commands in the **VPS SSH shell as `core`**
or your chosen operator, without sudo. Desktop runs as a separate
rootless Podman pod. Fedora Dev is optional. Allow time and disk
for a C++ source build. The build needs access to the pinned Arch Linux
archive, GitHub and the image registries.

On [Fedora CoreOS](https://github.com/oso-gato/fedora-bootstrap#install-fedora-coreos),
wait for Bootstrap's first boot to finish. The private trial uses its
rootless tools image for the browser probe. The host needs no layered
Python, Wayland or RDP packages. For private access use the host's normal
SSH service over Tailscale, or [Tailscale Serve](native/README.md#direct-tailscale-access-from-iphone-ipad-and-mac).

Clone once on the host. If you already have the source, enter the
`fedora-desktop` directory and run `./run.sh trial` there. Substitute
your checkout's path for `~/fedora-desktop` in later commands.

```sh
git clone --branch main https://github.com/oso-gato/fedora-desktop.git ~/fedora-desktop &&
  cd ~/fedora-desktop &&
  ./run.sh trial
```

The trial builds missing or outdated images first. To build separately,
use `./run.sh build`. The trial uses a temporary home, random loopback
ports and one-time secrets.
It logs in through the Guacamole HTTP tunnel, checks for graphics, opens
Foot with Alt+Enter and checks that the same terminal survives changes
from 1300×880 to 1032×1376 and back to 1024×724. It verifies a typed
command and checks that the final screen capture contains a nonempty
image at the expected size. The pixels stay in memory.
It removes its pod and credentials on exit. Built images are reusable.
Run it on an independently reviewed checkout before opening a new version.

## Start after validation

After the trial exits successfully with `PASS grim 1024x724 RGB capture`,
start the persistent desktop from an interactive VPS terminal.

```sh
cd ~/fedora-desktop && ./run.sh start && ./run.sh check
```

Save the separate RDP and web passwords printed on first start. Both
usernames are `omarchy`. Look for `Guacamole and viewport extension ready`.
Both ports listen only on the VPS loopback interface.

### Connect from a Mac

In a **local Mac terminal**, replace `100.x.y.z` with the VPS Tailscale
address and adjust `core` if needed. Leave this SSH tunnel open.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:13389:127.0.0.1:3389 \
  -L 127.0.0.1:18080:127.0.0.1:8080 core@100.x.y.z
```

- In Safari open [Guacamole](http://127.0.0.1:18080/guacamole/) with the web password.
- In Windows App connect to `127.0.0.1:13389` with the RDP password.
  Compare the certificate fingerprint with `./run.sh check` on the VPS.

Disconnect the client to leave applications running. Use `./run.sh stop`
only after saving work. For iPhone or iPad use the
[private Tailscale setup](native/README.md#direct-tailscale-access-from-iphone-ipad-and-mac).
The [connection and upgrade guide](native/README.md) includes Windows App profiles.

## Request a host-only test from Dev

This optional workflow is for development. It uses a separate checkout
at `/home/dev/work/desktop` inside [Fedora Dev](https://github.com/oso-gato/fedora-dev#open-a-project-and-enable-handoff).
The example continues the `desktop` job after its SELinux check on attempt 1.
Use the next available attempt number if your job has a different history.
After the offline checks pass, have the Dev `codex-box` submit a review
from the same project conversation with the candidate committed and clean.

```sh
id=$(host-check submit desktop 2 review \
    'Launcher and viewport checks passed in Dev. Verify software rendering and input in an isolated rootless pod.' \
    --reference 'oso-gato/fedora-desktop at the submitted commit, using the documented private trial' \
    --expect 'No GPU, shell ready, authenticated graphics, same Foot PID at all three sizes, command received, capture valid, test pod removed' \
    --next 'Record recipe and image IDs. Diagnose any failed step and submit a new attempt after the fix.') &&
  host-check status desktop
```

Register the host `reviews` conversation once with `codex-box session reviews`.
Otherwise custom requests stay in `codex-box inbox`. The reviewer independently
checks the source and revision, uses a separate build tree and runs
`./run.sh trial` on an authorized test host. It returns the recipe hash,
image IDs, observations and any missing capability through
[Bootstrap's review helper](https://github.com/oso-gato/fedora-bootstrap/blob/main/CHECKS.md).
No deployment is required. Dev receives a continuation in the originating
conversation. Inspect `host-check result "$id"` before advancing the build.
In a fresh shell, get the request ID from `host-check status desktop`.
The fixed `desktop` check only verifies the running image by ID. It cannot
establish that a new revision accepts keyboard input.

After acceptance, when that exact image is running, Dev can request a
fresh health check. Set `image_id` to the 64-digit image ID returned by
the host in the trial evidence. Keep the same clean revision. The first
`desktop` below is the job name and the second is the built-in check.

```sh
host-check submit desktop 3 desktop 'Check the accepted running image' "$image_id" &&
  host-check status desktop
```

A different image returns `blocked`. The host returns the container and
image IDs with a successful check. It rechecks both IDs after the probe.
The check never starts, replaces or deploys the desktop.

## Verification

See [engine selection and test limits](native/ENGINES.md) and
[AVC420 resize measurements](native/AVC.md). Run `python3 tests/native.py`
and `node tests/viewport.cjs` for offline launcher, protocol and viewport
tests. The [Webtop variant](webtop/README.md) remains available explicitly with
`./run.sh webtop` for the browser-only comparison.
