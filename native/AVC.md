# Freeform window resizing and H.264

This report records the earlier codec decision. See the
[server comparison](ENGINES.md) for the newer input and takeover tests.
The current product requests AVC420. The older comparison below is retained
for context.

The server in this build is [hypr-rdp 0.1.10](https://github.com/MuNeNICK/hypr-rdp/releases/tag/v0.1.10).
The direct RDP benchmark used **FreeRDP 3.34.2** as the client.
For web access, **Apache Guacamole 1.6.0** acts as the RDP client and
sends browser updates over a WebSocket. All three version numbers refer
to different software.

## Which setting to use

Use AVC420 for general-purpose RDP. It remains available at every tested
window size. Hyprland keeps one desktop and changes its resolution in
response to display updates. The browser still uses Guacamole. The
encoding of its private RDP connection is negotiated separately.

This server's [AVC444v2 implementation](https://github.com/MuNeNICK/hypr-rdp/blob/v0.1.10/src/egfx/avc444.rs)
requires widths divisible by four and even heights. When AVC444 was
requested, the encoder switched to AVC420 at 1470×956 and back to
AVC444 at 1472×956. Both codecs were measured at 1472×956 so the two
columns compare the same number of pixels.

## Client setup

Use [the dynamic profile](clients/omarchy-resize.rdp) with the SSH
forward from [the connection guide](README.md). On a Mac, enable
updating the session resolution when resizing if the app offers it.
Use the browser when the app only offers fixed sizes. The browser
fits the window locally during a drag. It requests an intermediate size
during sustained movement and the final size once the drag settles.

For the [patched Linux FreeRDP client](#freeform-drag-tests), run this from the native directory
after establishing the SSH forward. Verify the certificate fingerprint
against the host before accepting the connection.

```sh
xfreerdp clients/omarchy-resize.rdp /sec:nla /gfx:AVC420,small-cache:off
```

Some packages name the executable `xfreerdp3`. The flag controls FreeRDP's
graphics capability negotiation. It is separate from the server codec
setting. If the RDP client crashes on resizing, update the client or use
[the fit profile](clients/omarchy-fit.rdp). Local scaling avoids requesting
new server dimensions while dragging. Use the browser for true reflow
on clients that cannot resize reliably.

## What changed since the earlier benchmark

The [earlier run](BENCHMARK.md) paired hypr-rdp **0.1.6** with FreeRDP
**3.15.0**. That client crashed once while shrinking an H.264 session.
A separate incompatibility surfaced when connecting FreeRDP 3.34.2
to that old server. The client reported a reset with zero monitors.
The server [fixed this in 0.1.9](https://github.com/MuNeNICK/hypr-rdp/blob/v0.1.10/CHANGELOG.md#019---2026-11-22)
and 0.1.10 includes the fix. An input response alone can mask a fallback
to a different graphics path, so the new benchmark also checks the server's
encoder initialization log at each size.

## Freeform drag tests

The original failure could not be traced to a single cause. FreeRDP
3.15.0 initially passed a few discrete changes, then reported a memory
error and failed to show the next keystroke during continuous resizing
with the new server. Its fit profile passed eight sizes while keeping
the remote resolution fixed. Avoid dynamic resizing with that version.

The stock FreeRDP 3.34.2 X11 client hit a different issue during a drag
to 1543×973. The server stopped at 1444×878 because the client never
sent the final dimensions. The X11 client resizes its own window on
receiving an earlier server size. The [optional client patch](clients/freerdp-3.34.2-x11.patch)
keeps the local window in control when dynamic resolution is enabled.
It applies to the Linux X11 client only. It has no effect on Windows App,
Safari, or the server image.

For a Linux test build, use a disposable source tree of
[FreeRDP 3.34.2](https://github.com/FreeRDP/FreeRDP/tree/3.34.2).
From the Fedora Desktop native directory, set `FREERDP_SRC` to that tree,
then run the following before building the X11 client with H.264 enabled.

```sh
git -C "$FREERDP_SRC" apply --check "$PWD/clients/freerdp-3.34.2-x11.patch"
git -C "$FREERDP_SRC" apply "$PWD/clients/freerdp-3.34.2-x11.patch"
```

FreeRDP 3.34.2 also rejected the server's graphics capabilities with its
default small-cache request enabled. The tested command disables that
request. The codec throughput measurements used stock FreeRDP with this
cache option disabled. The subsequent freeform retest used the patch.

### Results with the X11 fix and AVC420

Across three RDP connections the harness issued 1,203 window-size
requests, including intermediate positions and starting sizes. At all
45 checkpoints, the compositor and fullscreen terminal reached the
requested size within one pixel per axis. The encoder logged AVC420
and the client displayed the response to two key probes at every stop.
The test included 16 seeded random sizes, rapid reversals, a tall
902×1325 window, a narrow 733×571 window and a 2560×1440 window.
A drag sent about 30 changes per second. Intermediate positions may
be combined. The desktop is not expected to reflow 30 times per second.

The browser completed the same 16 random targets through one WebSocket
using a 2× Chromium viewport. Its Guacamole connection negotiated
ClearCodec on the local RDP hop. Native AVC420 and browser access shared
the same terminal. The active RDP session released control to the
browser, then another native connection took back control. The terminal
process and window address stayed the same, including after further
resizing. Each takeover disconnects the previous viewer. Two clients
cannot independently size the same display at once.

Odd sizes round down to even dimensions. The current browser limit is
1920×1080 in landscape and 1080×1920 in portrait. The extension ignores
transient viewports below 100 CSS pixels on either axis. The direct
RDP tests exercised larger sizes. No finite sample covers every possible
window size or guarantees the behaviour of a different client.

## Measurements

Values in each cell are **AVC420 / AVC444**. More visible updates are
better. Lower traffic, delay and colour error are better.

| Display | Size | Scroll updates/s | Scroll Mbit/s | Key p50 ms | Foreground RGB error |
|---|---:|---:|---:|---:|---:|
| Reference | 1280×720 | 18.6 / 11.7 | 0.78 / 7.67 | 31.1 / 30.9 | 20.1 / 22.3 |
| Unfolded phone, landscape | 1024×724 | 18.3 / 12.9 | 0.78 / 8.37 | 27.0 / 31.4 | 20.6 / 18.4 |
| 13-inch tablet | 1376×1032 | 13.7 / 7.3 | 0.74 / 4.96 | 47.7 / 64.3 | 20.9 / 26.5 |
| 13-inch laptop | 1472×956 | 14.8 / 7.8 | 0.76 / 5.17 | 46.9 / 57.1 | 20.4 / 26.3 |
| 14-inch laptop | 1512×982 | 14.4 / 7.7 | 0.77 / 5.06 | 56.5 / 58.6 | 20.2 / 27.1 |
| Desktop window | 1920×1080 | 11.3 / 5.8 | 0.59 / 3.85 | 60.4 / 72.0 | 21.0 / 21.7 |

AVC420 delivered more distinct scrolling updates at every tested size
and used less bandwidth. AVC444 sometimes used less server CPU but
produced fewer visible updates. Text colour error varied between
frames and did not consistently favour AVC444.

Each row represents two trials per codec on a four-CPU, 16 GiB Linux
workspace without a GPU. The first pass used ascending device profiles
and the second reversed them. The server used Mesa llvmpipe, software
OpenH264 and a 30 fps capture limit. The same FreeRDP client advertised
AVC444 capability in both trials, with the small-cache flag off.
The server policy selected the actual encoder. The same Omarchy 4.6.1
terminal remained open while the test harness restarted the RDP listener
between codec policies.

Scrolling offered 20 changes per second for five seconds. A local X11
framebuffer reader counted distinct marker values. CPU is server CPU
seconds per elapsed second. Traffic is downstream payload at a loopback
TCP relay, excluding SSH and VPN overhead. Input p50 and p95 cover 24
key-to-visible-marker samples per size and codec. For colour, the test
compared a raw Wayland capture with the client's displayed terminal
after settling. Mean absolute RGB error uses bright coloured foreground
pixels, in 8-bit channel values. Lower error indicates a closer match for
that frame. It does not measure perceived readability. The [full data](avc.csv)
also cover idle resource use and moving colour tiles.

These were software-rendered session tests in isolated userspace with
the pinned compositor sources and release binaries. They did not include
a clean Fedora Podman build, the actual Hostinger route, Safari, Windows
App, physical Apple devices or HDR output. The drag tests inject a stream
of window or viewport dimensions and exercise the real clients and server.
They do not emulate a particular desktop window manager or pointer device.
