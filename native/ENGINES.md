# Choosing an RDP server for a CPU-only Omarchy pod

**Use hypr-rdp 0.1.10 with Apache Guacamole 1.6.0.** For this deployment
the most important criteria are keeping one Hyprland session, avoiding a
GPU and privileged host integrations, and reliably handing control from
one client to another. Omastation won on resize time and native input
latency. Its tested configuration needs changes before it is suitable for
this pod. Reconsider it if upstream supports production authentication for
an isolated desktop account without its physical workstation integration.

## What was compared

On 14 December 2026 we ran real servers against the same patched
Hyprland 0.56.2, Aquamarine 0.15.1, upstream Omarchy 4.6.1 and a rebuilt
Quickshell. Mesa llvmpipe rendered to CPU memory. No GPU or `/dev/dri`
was present. The Linux lab had a four-CPU cgroup limit and 16 GiB of
memory. Tests used loopback networking and isolated userspaces. This is
a resource budget similar to KVM 4, with different hardware and no WAN.

| Server | Result on this desktop |
|---|---|
| [hypr-rdp 0.1.10](https://github.com/MuNeNICK/hypr-rdp/tree/55f57ef5643560fcfed9ccdeef4d7689507b49e3) | Passed CPU rendering, AVC420, browser, takeover, input and live resizing. Uses a password file and NLA without PAM or a host service. Keeps one output between connections. |
| [Lamco 1.4.6](https://github.com/lamco-admin/lamco-rdp-server/tree/372b715d1beed086ceb2fb57b6fa0d00b1c10603) | With WLR capture, portals off and display-control mode changes enabled, resizing and input worked. On returning to RDP, the browser still reported a connected session in both takeover checks. Check BUSL-1.1 terms before use. |
| [Omastation 0.1.1](https://github.com/realazizk/omastation/tree/5992829e4967bd366771778df3bb00db67ac0007) | Its default capture path returned `Unsupported`. Explicit WLR capture, a painted cursor and CPU buffers worked. OpenH264 2.6 fell back to another codec. Building [Cisco OpenH264 2.7.0](https://github.com/cisco/openh264/tree/1bca62311e447fd9c39fc93de2c4b96cd5ce971c) enabled AVC420. One quick reconnect in an exploratory run missed the 10-second login deadline. |
| [Wayshare 0.4.0](https://github.com/wesleygrimes/wayshare/tree/257791a461fb1d30ab000a5ff6e5a64134216116) | The RDP service disabled itself because `zwp_linux_dmabuf_v1` was absent from this shared-memory compositor. No usable frame on this build. |

Omastation's normal target is a physical workstation with a local login,
lock screen and input fencing. We isolated it in a private network
namespace, used NLA with test credentials, disabled PAM and used no host
helper or compositor plugin. Its [own CLI](https://github.com/realazizk/omastation/blob/5992829e4967bd366771778df3bb00db67ac0007/src/main.zig#L53-L65)
limits that PAM bypass to development. Its timings describe that lab
configuration. The shipping pod keeps the host account and host PAM
configuration outside the desktop.

Webtop uses Wayland PixelFlux capture and Selkies browser streaming in
the [earlier comparison](BENCHMARK.md). It does not supply this native
RDP endpoint. GNOME Remote Desktop and KRDP target different compositors.
WayVNC alone provides VNC. These were architectural exclusions from
the RDP comparison.

## Switching devices

Only one client controls the desktop. For each test a native RDP client
opened Foot, Chromium took control, resized through 1376×1032, 390×844
and 1470×956, and opened a second terminal. A native client took control
again, resized to 1512×982 and typed a command. The previous terminal
PIDs stayed alive and a new marker proved input reached the session.

| Server | Browser yielded after native client launch, two trials |
|---|---|
| hypr-rdp | 413 and 486 ms |
| Omastation with OpenH264 2.7 | 1214 and 633 ms |
| Lamco | Both browser sessions still reported connected after 16 s, despite the new RDP connection taking control |

These times include client startup and browser polling at 200 ms intervals.
The test counted a closed WebSocket or a disconnected Guacamole client
as a yield. Two trials establish only the observed behavior.

**Did the application keep its contents?** With the 140 ms browser setting
we ran two extra round trips on hypr-rdp. A native client turned a blue
[marker](../tests/marker.py) green in a full-screen Foot window. The browser
inherited green, changed it after resizes and left the marker red. Native
RDP saw red, resized to 1512×982 and changed it back to green. We read
the pixels on each client and checked the original terminal PID throughout.

The first run used a 2× browser at 390×844, 844×680, 1032×1376 and 1470×956.
The second used a 3× browser with 34 drags of 20 viewport changes each,
including portrait, unfolded, tablet, laptop, oversize and 16 seeded
random windows. All 34 stops reached the intended monitor and browser
geometry and showed the expected color. Each run kept one browser socket
until native RDP took back control. These are finite samples.

**Switching back quickly.** Close the old client. Turn off auto-reconnect.
If the last client was just displaced, leave six quiet seconds before
asking it to take control again. We saw a refused fast return during testing.
The [pinned IronRDP server](https://github.com/Devolutions/IronRDP/blob/6af430b41431076097a1f8cc5e9dd6576165f14f/crates/ironrdp-server/src/server.rs#L3513-L3527)
has a five-second guard against a recently evicted peer seizing the
session back. Repeated attempts can extend it up to 30 seconds.

## Browser resize measurements

Each run used a fresh desktop, a 2× touch-capable Chromium viewport, one
Guacamole WebSocket and one terminal. Four runs per server, nine changes
per run. The timer started at the viewport change and stopped when the
Guacamole display reported the requested dimensions. After 500 ms we
checked the real Hyprland mode and the original terminal PID. These
numbers include the original 250 ms settling interval used for the
comparison. The shipping extension now uses 140 ms.
They do not measure the final painted pixel. The 95th percentile uses
the nearest rank. [Raw times](reflow.csv) are in milliseconds.

| Server | Passed | Median | 95th percentile | Longest |
|---|---:|---:|---:|---:|
| hypr-rdp | 36/36 | 684.5 | 1091 | 1362 |
| Lamco | 36/36 | 708 | 953 | 1283 |
| Omastation | 36/36 | 558.5 | 851 | 1025 |

Hypr-rdp and Lamco ran in alternating order. Omastation ran in a later
batch through a local relay to its isolated network namespace. All three
also passed the original 35 Chromium checkpoints with odd dimensions,
rapid drag reversals and 24 intermediate events per drag segment.

## Browser timing choice

We then compared three settings on hypr-rdp. Each had 27 independent
changes across three runs. Each run ended with a continuous sequence of
144 intermediate window sizes including direction reversals. The last
window was 1513×901. Every run reached 1512×900 on the monitor, retained
the terminal and kept its original socket.

| Pause / sustained interval | Median resize | 95th percentile | Median time to settle after drag | Mean RDP server CPU seconds per run |
|---|---:|---:|---:|---:|
| 250 / 750 ms | 665 ms | 932 ms | 703 ms | 0.83 |
| 140 / 450 ms | 602 ms | 1014 ms | 985 ms | 0.90 |
| **140 / 750 ms** | **551 ms** | 1016 ms | **682 ms** | 0.84 |

The selected 140 / 750 ms setting lowered the median resize time with
little change in server CPU. The 95th percentile increased by 84 ms in
this small sample. Sending more intermediate updates made the last
resize slower. [Timing samples](timing.csv) include the drag duration
and number of observed display changes.

## Visible key response

We sent alternating keys to a full-screen Foot process. A small rectangle
changed color near its center on every key. We sampled the decoded X11
client window or the Guacamole display canvas until the requested color
appeared. Each path had two runs of eight keys at nine sizes. We reversed
server order on the second run and used the same local relay on both.
All 576 probes produced the correct color. [Individual samples](keys.csv)
are in milliseconds.

| Server and client | Median | 95th percentile | Server CPU seconds per run |
|---|---:|---:|---:|
| hypr-rdp, native | 54.5 | 135 | 3.47, 3.64 |
| Omastation, native | 37 | 114 | 1.73, 2.10 |
| hypr-rdp, browser | 54 | 161 | 0.88, 0.90 |
| Omastation, browser | 53 | 175 | 0.61, 0.84 |

CPU seconds cover the RDP server process from client launch through
disconnect, including resizing. They exclude rendering, the client and
gateway. The browser and RDP probes use different input and sampling
mechanisms. Compare engines within each path. These short terminal tests
do not predict video, WAN performance or total VPS load.

Native tests used FreeRDP 3.15.0 as a lab client with auto-reconnect off.
The server logs confirmed software AVC420. The browser connection used
both guacd and its FreeRDP 2.11.7 libraries. The gateway negotiated
ClearCodec with hypr-rdp, RemoteFX Progressive with Lamco and mostly
planar updates with Omastation. The browser receives Guacamole display
instructions. It does not decode the server's RDP H.264 stream.

## Verifying the packaged session

The [trial](trial.py) uses Apache's HTTP tunnel on a private loopback
port. It checks authenticated graphics, sends Alt+Enter, checks a new
Foot window at 1300×880, 1032×1376 and 1024×724 and types a command that
creates a random marker under `/run/desktop`. It fails if the marker is
missing. The final step checks a nonuniform RGB capture in memory.
This distinguishes a terminal that accepts input from one displaying
an error. Like [Guacamole.Client](https://github.com/apache/guacamole-client/blob/1.6.0/guacamole-common-js/src/main/webapp/modules/Client.js),
it sends keepalives every five seconds. These never count as frames.

In the earlier isolated Linux userspace, the two-size trial received graphics, kept
the same Foot PID at both sizes and created the marker. A second run
paused the main reader for 17 seconds after the first frame. Keepalives
continued and the same checks passed. Browser tests above used the
WebSocket path instead. We built the pinned Hyprland,
Aquamarine and Quickshell sources and verified the Omarchy archive.
Access to the pinned Arch package archive returned HTTP 403. The runtime
test fixture used locally available Arch libraries and tools extracted
from the earlier Webtop image, with the new Omarchy session and binaries.
The production Containerfile obtains its packages from Arch and never
uses that image. A fresh network build remains unverified.

**The packaged trial passed twice at native CPU speed.** A disposable
Fedora 45 environment ran rootless Podman 6.2.1 with no GPU. It used
the desktop fixture above, the digest-pinned guacd image and the gateway
built from its pinned Apache parent. The outer lab isolated the engine
and provided read-only sysfs for the nested containers. No ports were
published outside the lab.

| Entry point | Elapsed including cleanup | Foot PID at 1300×880 and 1024×724 |
|---|---:|---:|
| `native/run.sh trial` | 18 s | 1292 |
| Repository `./run.sh trial` | 28 s | 1289 |

Both runs started at 1920×1080, authenticated, received graphics, opened
Foot with Alt+Enter and verified a command in that terminal after both
resizes. Neither left a pod, container or secret. The launcher accepts
the split ID ranges used by this engine and starts a small init process
to forward shutdown signals. These results cover the packaged HTTP tunnel
test with normal deadlines. They do not include a clean Arch rebuild.

We also tested the pod in a disposable Fedora 44 VM with SELinux enforcing,
rootless Podman 5.8.11, four emulated CPUs, no GPU and no KVM acceleration.
The Apache gateway image was built from its pinned parent. The desktop
image was assembled from the test fixture described above. Both used
local recipe labels to exercise launcher selection. Those labels identify
build inputs and cannot attest to image provenance.

With real-time deadlines, CPU emulation was too slow for reliable capture.
The compositor missed the server's two-second frame deadline at startup.
An operator resize to 640×512 got a first frame. The trial opened Foot and
observed 1300×880, then stalled on the return resize. We stopped the run
and verified no trial pod or credentials remained. The launcher now bounds
the entire input test. This is a failed real-time emulation run. It cannot
predict throughput on a hardware-virtualized VPS.

## Integration run on 16 December 2026

We rebuilt the patched desktop components and tested the launcher with
rootless Podman 6.2.1, the two pinned Apache images and a local desktop
fixture. This lab had no GPU. Its Arch dependencies came from the
previously cached runtime described above. The launcher used a temporary
image label to exercise selection. The test does not verify a clean
online build. The production Containerfile uses the Arch archive and
pinned upstream sources.

* The earlier compositor advertised a capture source without its matching
  copy manager. A real `grim` capture crashed. In this software build the
  patch keeps the supported WLR capture path. With Mesa llvmpipe the
  red and green frames each matched all 576 sampled pixels.
* The packaged trial authenticated through Guacamole and kept Foot PID
  1235 through 1300×880, 1032×1376 and 1024×724. The shell executed a
  command after resizing. A nonuniform 1024×724 RGB frame passed the
  capture check. The temporary pod and secrets were gone afterward.
* The persistent pod passed `start`, `check`, `stop`, `start` and `check`.
  A home file, certificate fingerprint, container ID and both secret
  identities survived. RDP and web ports were bound to loopback.
* The [browser test](../tests/resize.cjs) passed 43 checkpoints at 2×
  and 43 at 3×, each with one WebSocket connection. A Dev validation
  request during the 2× run first supplied the wrong image ID. The host
  blocked it. The matching request returned the same container ID and a
  live 1366×1024 output. The browser continued resizing.

The [handoff record](https://github.com/oso-gato/fedora-bootstrap/blob/main/VALIDATION.md)
distinguishes the host health check from the interactive trial.

## Device coverage and limits

The [resize test](../tests/resize.cjs) includes phone portrait and
landscape, near-square unfolded layouts, 13-inch iPad portrait and
landscape, 1470×956 and 1512×982 MacBook layouts and resizable desktop
windows. The phone inner-display sizes 640×512, 768×600, 844×680 and
960×768 are representative logical viewports. The exact device dimensions
are unverified. The expanded Chromium test passed all 43 checkpoints at
both 2× and 3× density, using one socket per run. A separate native test verified eight visible
keys at each of eleven sizes including all four unfolded sizes and a
return to 390×844. Linux WebKitGTK 2.52.6 passed 18 geometry checks
with the same Foot process, including the unfolded sizes.

See [client settings and previous AVC420 tests](AVC.md) and
[how to repeat the browser checks](README.md). No physical iPhone,
iPad, Mac, Safari, Windows App, HDR monitor or Hostinger VPS was used.
