# One Omarchy desktop over RDP and the web

**Validation scope.** Check the [engine comparison](ENGINES.md) for the
tested paths and limitations. Verify a clean image build and trial on an
isolated Fedora machine with access to the Arch archive before deployment.

Hyprland keeps one resizable Wayland display called `hypr-rdp-1`. The
[hypr-rdp server](https://github.com/MuNeNICK/hypr-rdp/tree/v0.1.10) captures
that output and adjusts its resolution for the active client. A native RDP client connects
directly. A browser goes
through [Apache Guacamole](https://guacamole.apache.org/doc/gug/guacamole-architecture.html)
and its private guacd proxy to the same server.

The latest accepted connection takes control and disconnects the previous
client. Close the old client and disable automatic reconnection. If switching
back immediately after a takeover, wait six seconds before reconnecting.
Repeated reconnects during the server's [cooldown](ENGINES.md#switching-devices)
can extend the delay. Disconnecting leaves
windows and unsaved work in memory. Stopping the pod, logging out of
Hyprland or rebooting ends the session. Save first. The named home volume
retains files and settings across restarts.

## Start on the Fedora Bootstrap host

Run from this directory as the non-root operator on x86-64. Rootless Podman
needs its standard init helper (catatonit on Fedora) and UID and GID maps
covering container IDs 979 through 1001. Separate ranges can cover these
IDs. Podman runs the desktop and the two Apache services together.
No Portainer setup is needed.

Use the [first-run guide](../README.md#try-it-privately) to clone the
repository. From this directory, run the private trial first. It builds
any missing or outdated images.

```sh
./run.sh trial
```

Once the trial passes, launch the persistent session and verify it.

```sh
./run.sh start && ./run.sh check
```

The launcher retries readiness for two minutes. The last check can finish
after that window. A trial then allows up to three minutes for the real
Guacamole tunnel, graphics, keyboard input and server-side resize. It
reports the image IDs and separate hashes for the image recipe and launch
settings. A trial uses a temporary home and removes its own pod and secrets
on exit. After a host crash or forced kill, inspect `podman pod ps` and
`podman secret ls` for the matching random `omarchy-test-` prefix before
removing any leftovers.

On first start, save the two generated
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
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:13389:127.0.0.1:3389 \
  -L 127.0.0.1:18080:127.0.0.1:8080 core@YOUR_TAILSCALE_HOST
```

* Open [Guacamole](http://127.0.0.1:18080/guacamole/) with the web password.
* Connect your RDP client to `127.0.0.1:13389` with the RDP password.
  Verify the self-signed certificate fingerprint against `./run.sh check`.
  Only the internal guacd hop skips certificate verification on pod loopback.
* Alt+Enter opens Foot. Alt+Space opens the menu. Alt+1 through Alt+4
  switch workspaces. Audio and file redirection are off.

## Direct Tailscale access from iPhone, iPad and Mac

For mobile access, an administrator can optionally proxy the two loopback
listeners with [Tailscale Serve](https://tailscale.com/kb/1242/tailscale-serve).
Restrict tailnet policy to your own devices and these ports first.
Run the Serve commands from an administrator account with sudo access.
On stock CoreOS, `core` has sudo and the `tailscale` command controls
Bootstrap's VPN container on the host network. The mutable Cloud setup
does not grant a new `core` account passwordless sudo. From an existing
root console, omit `sudo`. Keep the pod running under the
non-root operator. Check `sudo tailscale serve status` and keep existing
mappings intact. HTTPS needs
MagicDNS and certificates enabled for the tailnet. Do not use Funnel or
open public firewall ports.

```sh
sudo tailscale serve --bg --https=443 http://127.0.0.1:8080
sudo tailscale serve --bg --tcp=3389 tcp://127.0.0.1:3389
sudo tailscale serve status
```

Use the HTTPS name reported by Serve with `/guacamole/` appended. Add that
same fully qualified host in Windows App on port 3389. For an importable
Mac profile, run `./run.sh profile YOUR-HOST.YOUR-TAILNET.ts.net > omarchy.rdp`.
It contains no password. Verify the RDP fingerprint separately. The TCP
proxy preserves RDP's own TLS and Network Level Authentication.
To retire only these mappings use `sudo tailscale serve --https=443 off`
and `sudo tailscale serve --tcp=3389 off` if you created them.

## Window size and handoff

Start with a fullscreen browser on a phone, tablet or laptop. On a large
monitor, drag the browser to the window size you want. The Guacamole
extension requests the visible content area in CSS pixels, independent of
Retina density. It sends the latest size after a 140 ms pause and requests
an intermediate size after 750 ms during a continuous drag. Applications
can reflow because the Wayland display changes size. A late RDP control
channel gets up to three retries. Pinch zoom is client-side.

The browser uses a 1920×1080 landscape or 1080×1920 portrait budget and
rounds down to even dimensions. A 2400×1350 window requests 1920×1080.
A 390×844 phone requests 390×844. A viewport under 100 CSS pixels on
either axis is ignored during transitions. Very narrow windows scale a
desktop of at least 320×240. Leave automatic fit enabled. Browser chrome
and safe areas reduce usable space. The web limits do not apply to native RDP.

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

For a handoff test, open Foot in the browser, run `echo $$` and leave it open.
Connect over RDP, verify the same terminal history and run `echo $$` again.
Return through the browser and compare both shell process IDs. On the VPS,
`podman exec fedora-desktop hyprctl -i 0 -j clients` should report the same
window address and PID at each step. The health check verifies the compositor,
shell, listeners, HTTP endpoint and viewport extension. Use this separate test for interaction.

For a visual check on a disposable desktop, connect over RDP first. From
this directory on the test host, open a new full-screen test terminal.

```sh
podman exec -d fedora-desktop bash -ec '
    export WAYLAND_DISPLAY=$(hyprctl -j instances | jq -er ".[0].wl_socket")
    exec foot --fullscreen python -c "$1"
' marker "$(cat ../tests/marker.py)"
```

Press `g` in the RDP window. Take control in the browser and check that
the green patch is still visible. Resize, press `r`, and check for red.
Return over RDP, verify red after another resize and press `g` again.
Press `x` to close the test terminal. Allow six seconds between takeovers.

To verify a resize on the host, run
`podman exec fedora-desktop hyprctl -i 0 -j monitors` and compare the
width and height before and after dragging. For automated checks, run
`node ../tests/viewport.cjs`. The optional end-to-end tests require
Playwright with Chromium. They take control of the active desktop. Use a
disposable test profile. From a Bash shell on the pod host run the following.

```sh
read -rs -p 'Web password ' web_password
printf '%s' "$web_password" | node ../tests/resize.cjs
printf '%s' "$web_password" | node ../tests/resize.cjs --3x
printf '%s' "$web_password" | node ../tests/measure.cjs
printf '%s' "$web_password" | node ../tests/measure.cjs --keys
unset web_password
```

The resize test checks real monitor geometry through rapid drags at
2× or 3× density. The measurement script reports Guacamole display time.
With `--keys` it opens a full-screen Foot process with a small color target
and times eight visible responses per size. The test reads pixels on
the browser canvas. Set `CHROMIUM` to use an existing browser executable.

## Recovery, updates and credential rotation

Use `./run.sh check` to inspect an existing installation without starting it.
Use `./run.sh start` to resume a stopped pod. Both commands check the image
recipe, launch settings, container membership and credential metadata.
Neither command replaces a running desktop. If startup fails, keep logs
private and check the three services individually.

```sh
podman ps -a --pod
podman logs --tail 40 fedora-desktop
podman logs --tail 40 omarchy-guacd
podman logs --tail 40 omarchy-web
```

A failed initial creation rolls back the resources created by that attempt.
After Podman starts the full pod, a readiness timeout leaves it available
for diagnosis. If the pod is incomplete or the launch profile changed,
including an upgrade from a version without a launch hash, recreate it as
described below. If ownership cannot be verified, inspect the pod before
taking any action. A matching name alone does not establish ownership.

Build once per version and reuse the image. After saving work, run
`./run.sh stop` and `podman pod rm omarchy-native` to retire the containers.
Run `./run.sh build` for a changed image and `./run.sh` to recreate the pod.
Changes limited to `run.sh` or `mapping.sh` reuse the built images.
The profile stays in `omarchy-native-home`. The upgrade from hypr-rdp 0.1.6
with the resizable profile to 0.1.10 reuses the same credentials.
Upgrading from the earlier fixed display
creates a new password pair because the old mapping pins the resolution.
Save the new credentials. The old `omarchy-rdp` and `omarchy-mapping` secrets
remain available for rollback until you remove them.

New Guacamole secrets record the mapping script digest and RDP secret ID.
The launcher accepts older unlabelled pairs with the original resizable
mapping. Rotate the pair if the mapping changes, the passwords are lost
or the secrets no longer match. Remove the two current secrets with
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
