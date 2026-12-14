# Earlier benchmark with hypr-rdp 0.1.6

For the current server and freeform window tests see [AVC420 and live resizing](AVC.md).

Use the [native launcher](README.md) for a browser and RDP that take turns
on one session. Prefer the browser when frequently resizing a window.
Prefer direct RDP with H.264 when bandwidth matters and the size stays
stable. Webtop delivered smoother motion here. Its tested configuration
provides browser access only.

## How the window changes

Hyprland keeps one managed headless output. The active client determines
its size. Guacamole sends RDP Display Control updates after window changes.
The viewport extension converts physical pixels to logical pixels and limits
the requested area to 1920×1080. Keeping scale at 1 lets applications use
the new space. Browser auto-fit covers the interval until the server catches up.

* Chromium resized from 1280×720 through the unfolded phone, tablet, Air,
  Pro and external-display window sizes on one connection. The compositor
  and fullscreen Foot window both reached each target. The five changes
  were observed within 0.35–0.53 s on loopback, sampled at roughly 0.3 s
  intervals. This measures server geometry. It excludes the initial login
  and does not measure time to the final visible pixel.
* A separate touch-enabled Chromium run at 2× device scale used one
  WebSocket. It tested all five device profiles, 2400×1350 → 1920×1080,
  1301×881 → 1300×880 and a return to 1024×724. WebKitGTK also passed
  1024×724 → 1376×1032 → 1512×982 → 1024×724.
* FreeRDP 3.15.0 with `+dynamic-resolution -gfx` negotiated ClearCodec and
  resized through all six targets and back to the phone size. The same
  connection continued accepting keystrokes after each resize. With
  H.264, the client crashed in a live shrink test. Reconnecting and explicitly
  sizing the client window worked at every target. The desktop, terminal PID and window address
  survived the client changes. A client disconnect differs from logging
  out of the desktop or restarting the pod, which ends the session.
* A browser took control while a 1920×1080 native RDP client was still
  connected. FreeRDP reported disconnection by another connection. Foot
  retained the same window and PID through the browser resize sweep to
  1024×724. A separate test with only a new FreeRDP connection size
  inherited the prior output until a display update was requested.
* Use single-monitor dynamic resolution where supported. On Apple clients
  without a working dynamic option, use the browser to change the
  desktop size. Do not assume a particular codec or FreeRDP command-line
  option is exposed in Windows App.

## Starting sizes

These are representative content areas in logical pixels. They are test
inputs, including an estimate for the unfolded landscape phone. The browser
uses available space automatically. On the Studio Display, start around
1470×956 for scrolling and use the larger window for static work.

| Profile | Content area | Guacamole | RDP H.264 | RDP ClearCodec | Webtop |
|---|---:|---:|---:|---:|---:|
| Reference | 1280×720 | 16.9 | 15.8 | 17.4 | 19.7 |
| Unfolded phone, landscape | 1024×724 | 16.5 | 18.3 | 19.1 | 20.0 |
| iPad 13-inch | 1376×1032 | 14.1 | 12.0 | 17.4 | 18.2 |
| MacBook Air 13-inch | 1470×956 | 14.6 | 13.6 | 18.7 | 19.1 |
| MacBook Pro 14-inch | 1512×982 | 13.5 | 13.2 | 19.0 | 19.9 |
| Studio Display, window | 1920×1080 | 9.7 | 10.1 | 15.6 | 19.9 |

Entries show **distinct updates per second** during terminal scrolling
with 20 changes offered per second. The [full measurements](comparison.csv)
include CPU, memory, both directions of traffic, input delays and motion.

## Cost at 1470×956

| Path | CPU cores scrolling | Downstream Mbit/s scrolling | Key p50 / p95 (ms) |
|---|---:|---:|---:|
| Guacamole | 2.90 | 11.00 | 55.2 / 121.3 |
| RDP H.264 | 2.43 | 0.52 | 65.5 / 103.7 |
| RDP ClearCodec | 2.22 | 81.56 | 33.9 / 67.9 |
| Webtop | 1.40 | 15.24 | 44.9 / 237.6 |

ClearCodec handled live changes well but used much more bandwidth than
H.264 on this workload. Guacamole compressed that traffic for the browser
at additional CPU cost. When a build is running, leave CPU headroom by
using a smaller window. The 1920×1080 browser limit bounds the cost of
oversized windows. It does not reserve CPU for other applications.

## Test conditions and limits

Runs used a CPU-only Linux workspace limited to four CPUs and 16 GiB RAM.
The real Hostinger VPS, Tailscale route, physical Apple devices, Safari,
touch ergonomics and HDR output were outside the test. Native RDP here means
the Linux FreeRDP client. Browser performance used Chromium 156. WebKitGTK
was a separate compatibility check. An isolated Arch userland provided
libraries for the session tests. The clean Fedora rootless Podman build and
deployment remain unverified.

Both desktops used Omarchy 4.6.1 with Mesa llvmpipe and no GPU device.
Webtop used the Wayland PixelFlux and Selkies path with software x264.
The other paths used a separate source-built Hyprland and Aquamarine
session with hypr-rdp 0.1.6. Guacamole 1.6.0 negotiated ClearCodec.
The capture limit was 30 fps. Webtop and H.264 clients reconnected at
each size. Guacamole and direct ClearCodec changed size in place.

Each path and size had two passes. Each included three seconds idle, 12
key-to-visible-marker samples, five seconds of terminal scrolling and
five seconds of moving colored cells at 24 changes per second. A local
X11 framebuffer reader sampled an eight-bit Gray code in the terminal.
Counts reflect distinct observed changes. Compressed frames, dropped
updates and sampling delays affect this measure. This short synthetic
workload cannot predict video frame rates or network latency.

The CSV uses `web` for Webtop, `guac` for Guacamole, `direct` for native
RDP H.264 and `clear` for native RDP ClearCodec. CPU is process-tree CPU
seconds per wall second. Memory is proportional set size in MiB. Server
cost includes guacd and Tomcat for Guacamole only. Client and relay CPU
are excluded, though they shared the same machine. Traffic counts bytes
at a TCP relay with no SSH or VPN overhead. Per-phase rates are means of
two runs. Input p50 and p95 pool 24 observations per size and path.
