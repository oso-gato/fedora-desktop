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

Use the non-root [Fedora Bootstrap](https://github.com/oso-gato/fedora-bootstrap)
operator on an x86-64 host. Keep this pod separate from
[Fedora Dev](https://github.com/oso-gato/fedora-dev). Allow time and disk
for a C++ source build. The build needs access to the pinned Arch Linux
archive, GitHub and the image registries.

```sh
./run.sh build
./run.sh trial
```

The trial uses a temporary home, random loopback ports and one-time secrets.
It logs in through the Guacamole HTTP tunnel, checks for graphics, opens
Foot with Alt+Enter and checks that the same terminal survives changes
from 1300×880 to 1032×1376 and back to 1024×724. It verifies a typed
command and checks that the final screen capture contains a nonempty
image at the expected size. The pixels stay in memory.
It removes its pod and credentials on exit. Built images are reusable.
Run it on an independently reviewed checkout before opening a new version.

## Request a host-only test from Dev

From the Dev `codex-box`, use a clean committed checkout in
`~/work/fedora-desktop`. After the offline checks pass, submit a review.
Choose the next attempt number for this project.

```sh
id=$(host-check submit fedora-desktop 1 review \
    'Launcher and viewport checks passed in Dev. Verify software rendering and input in an isolated rootless pod.' \
    --reference 'oso-gato/fedora-desktop at the submitted commit, using the documented private trial' \
    --expect 'No GPU, shell ready, authenticated graphics, same Foot PID at all three sizes, command received, capture valid, test pod removed' \
    --next 'Record recipe and image IDs. Diagnose any failed step and submit a new attempt after the fix.')
host-check status fedora-desktop
```

Register the host `reviews` conversation once with `codex-box session reviews`.
Otherwise custom requests stay in `codex-box inbox`. The reviewer independently
checks the source and revision, uses a separate build tree and runs
`./run.sh trial` on an authorized test host. It returns the recipe hash,
image IDs, observations and any missing capability through
[Bootstrap's review helper](https://github.com/oso-gato/fedora-bootstrap/blob/main/CHECKS.md).
No deployment is required. Dev receives a continuation in the originating
conversation. Inspect `host-check result "$id"` before advancing the build.
The fixed `desktop` check only verifies the running image by ID. It cannot
establish that a new revision accepts keyboard input.

After acceptance, when that exact image is running, Dev can request a
fresh health check. Use the full local image ID from the trial or build
record and the next attempt number. Keep the same clean revision.

```sh
host-check submit fedora-desktop 2 desktop 'Check the accepted running image' "$image_id"
host-check status fedora-desktop
```

A different image returns `blocked`. The host returns the container and
image IDs with a successful check. It rechecks both IDs after the probe.
The check never starts, replaces or deploys the desktop.

## Start after validation

```sh
./run.sh start
./run.sh check
```

Save the two passwords printed on first start. Both usernames are
`omarchy`. The ports listen only on host loopback. Follow the
[private connection and upgrade guide](native/README.md) for a Mac SSH
forward, Tailscale access from Apple devices and a Windows App profile.
Use `./run.sh stop` only after saving work.

## Verification

See [engine selection and test limits](native/ENGINES.md) and
[AVC420 resize measurements](native/AVC.md). Run `python3 tests/native.py`
and `node tests/viewport.cjs` for offline launcher, protocol and viewport
tests. The [Webtop variant](webtop/README.md) remains available explicitly with
`./run.sh webtop` for the browser-only comparison.
