# One Omarchy desktop over RDP and the web

**Experimental.** The CPU-only desktop and client handoff passed an isolated
session test. A clean build and startup of the entire Podman pod still need
verification on a Fedora host with access to the Arch package archive.

Hyprland owns a single 1280×720 Wayland display called `DESKTOP`. The
[hypr-rdp server](https://github.com/MuNeNICK/hypr-rdp/tree/v0.1.6) captures
that existing output. A native RDP client connects directly. A browser goes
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

For a handoff test, open Foot in the browser, run `echo $$` and leave it open.
Connect over RDP, verify the same terminal history and run `echo $$` again.
Return through the browser and compare both shell process IDs. On the VPS,
`podman exec fedora-desktop hyprctl -i 0 -j clients` should report the same
window address and PID at each step. The health check verifies the compositor,
shell, listeners and HTTP endpoint. Use this separate test for interaction.

## Update and rotate credentials

Build once per version and reuse the image. After saving work, run
`./run.sh stop` and `podman pod rm omarchy-native` to retire the containers.
Run `./run.sh build` for a changed image and `./run.sh` to recreate the pod.
The profile stays in `omarchy-native-home`. To rotate passwords, remove
the two secrets with `podman secret rm omarchy-rdp omarchy-mapping` between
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
  stay-awake setting and 1× scale. This variant uses a fixed output for
  continuity and publishes only to host loopback. Guacamole adds browser
  access at the cost of an extra protocol conversion.
