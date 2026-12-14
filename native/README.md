# One Omarchy desktop over RDP and the web

**Experimental.** The CPU-only desktop and client handoff passed an isolated
session test. A clean build and startup of the entire Podman pod still need
verification on a Fedora host with access to the Arch package archive.

Hyprland keeps one resizable Wayland display called `hypr-rdp-1`. The
[hypr-rdp server](https://github.com/MuNeNICK/hypr-rdp/tree/v0.1.10) captures
that output and adjusts its resolution for the active client. A native RDP client connects
directly. A browser goes
through [Apache Guacamole](https://guacamole.apache.org/doc/gug/guacamole-architecture.html)
and its private guacd proxy to the same server.

The latest authenticated connection takes control and disconnects the previous
client. Close a client that keeps auto-reconnecting. Disconnecting leaves
windows and unsaved work in memory. Stopping the pod, logging out of
Hyprland or rebooting ends the session. Save first. The named home volume
retains files and settings across restarts.

## Start on the Fedora Bootstrap host

Run from this directory as the non-root operator on x86-64 with the usual
rootless Podman subordinate UID and GID ranges. Podman runs the desktop and the two Apache services together. No Portainer setup is needed.

```sh
./run.sh build
./run.sh
./run.sh check
```

Allow time for startup before checking. On first start, save the two generated
passwords in a password manager. Both logins use `omarchy`. The launcher
stores the RDP password and private Guacamole XML as persistent Podman secrets.
The XML contains both passwords in plaintext. Treat Podman storage, the desktop
and its applications as trusted. Keep this single-user service private.

Both variants use the name `fedora-desktop` for the Bootstrap validation probe.
If Webtop already exists, the launcher stops before changing it. After saving
work, you can stop it and rename it with `podman stop fedora-desktop` and
`podman rename fedora-desktop webtop-saved`. Each variant has its own home.

## Connect from your computer

Forward both host loopback ports over SSH using the VPS Tailscale name.

```sh
ssh -N -o ExitOnForwardFailure=yes -L 13389:127.0.0.1:3389 -L 18080:127.0.0.1:8080 core@YOUR_TAILSCALE_HOST
```

* Open [Guacamole](http://127.0.0.1:18080/guacamole/) with the web password.
* Connect your RDP client to `127.0.0.1:13389` with the RDP password.
  Verify the self-signed certificate fingerprint against `./run.sh check`.
  Only the internal guacd hop skips certificate verification on pod loopback.
* Alt+Enter opens Foot. Alt+Space opens the menu. Alt+1 through Alt+4
  switch workspaces. Audio and file redirection are off.

## Window size and handoff

Start with a fullscreen browser on a phone, tablet or laptop. On a large
monitor, drag the browser to the window size you want. The Guacamole
extension requests the visible content area in CSS pixels, independent of
Retina density. After a 250 ms pause it sends a display update. Applications
can reflow because the Wayland display changes size. A late RDP control
channel gets up to three retries. Pinch zoom is client-side.

The browser preserves aspect ratio within 1920×1080 and rounds down to even
dimensions. A 2400×1350 window requests 1920×1080. Tiny resize events below
480×320 are ignored. This cap applies only to the web client. Leave automatic
fit enabled. Browser chrome and safe areas can reduce usable space.

For native RDP, use one display and turn off full Retina resolution.
The following profiles use the SSH forward above and contain no passwords.
Verify the certificate as described above. Some clients ignore imported
settings. Check the corresponding display options in your app.

* [Resize the desktop](clients/omarchy-resize.rdp) enables dynamic
  resolution. Applications can reflow when you drag a window edge.
* [Fit the existing desktop](clients/omarchy-fit.rdp) turns off dynamic
  resolution and enables local scaling for older clients. Applications
  keep their layout. Text may soften as the client scales the image.

Use the browser for a resizable workspace if the RDP client has trouble
changing resolution. Reconnecting alone can inherit the previous size.
See the [AVC measurements and client settings](AVC.md) for version details.
Close the first client before switching to avoid competing reconnects.

For a handoff test, open Foot in the browser, run `echo $$` and leave it open.
Connect over RDP, verify the same terminal history and run `echo $$` again.
Return through the browser and compare both shell process IDs. On the VPS,
`podman exec fedora-desktop hyprctl -i 0 -j clients` should report the same
window address and PID at each step. The health check verifies the compositor,
shell, listeners, HTTP endpoint and viewport extension. Use this separate test for interaction.

To verify a resize on the host, run
`podman exec fedora-desktop hyprctl -i 0 -j monitors` and compare the
width and height before and after dragging. For automated checks, run
`node ../tests/viewport.cjs`. The optional end-to-end test requires
Playwright with Chromium and takes control of the active desktop. From a
Bash shell on the pod host, run the following with a test profile.

```sh
read -rs -p 'Web password ' web_password
printf '%s' "$web_password" | node ../tests/resize.cjs
unset web_password
```

## Update and rotate credentials

Build once per version and reuse the image. After saving work, run
`./run.sh stop` and `podman pod rm omarchy-native` to retire the containers.
Run `./run.sh build` for a changed image and `./run.sh` to recreate the pod.
The profile stays in `omarchy-native-home`. The upgrade from hypr-rdp 0.1.6
with the resizable profile to 0.1.10 reuses the same credentials.
Upgrading from the earlier fixed display
creates a new password pair because the old mapping pins the resolution.
Save the new credentials. The old `omarchy-rdp` and `omarchy-mapping` secrets
remain available for rollback until you remove them.

To rotate passwords, remove the two current secrets with
`podman secret rm omarchy-resize-rdp omarchy-resize-mapping` between
removing and recreating the pod. If setup failed halfway, remove only the
secret that exists. To renew the certificate, move the certificate and key
under `~/.local/state/omarchy/` inside the desktop home before restarting,
then verify the new fingerprint.

## Build inputs and tradeoffs

* [Omarchy 4.6.1](https://github.com/omacom/omarchy/tree/v4.6.1) supplies the
  shell, theme, configuration and commands. This is a desktop session with
  a small app set. Boot, disk, power, hardware and system update actions
  from a full Arch installation are outside its scope.
* The Arch userland is isolated from Fedora. Package signatures stay enabled.
  The build pins Arch, upstream sources, Apache images and the RDP release.
  Review and refresh the snapshot and pins together for security fixes.
* Local patches to Hyprland and Aquamarine render to offscreen buffers with
  Mesa llvmpipe. Capture uses Wayland shared memory. There is no host GPU
  mount, Xorg capture server, PixelFlux, Selkies or Webtop dependency.
* [DigitalOcean's design](https://github.com/digitalocean/droplet-1-clicks/tree/a7d48c1f39cbc7894c02df59bb7629c2651d676a/omarchy-arch)
  informed the server choice, certificate, password file, Alt shortcuts,
  stay-awake setting and 1× scale. This variant keeps the managed display
  alive across disconnects and publishes only to host loopback. Guacamole adds browser
  access at the cost of an extra protocol conversion.
