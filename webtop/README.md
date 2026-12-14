# Webtop browser-only comparison

For **native RDP and browser access to one running desktop**, see the
[source build](../native/README.md). The launcher below is the
browser-only Webtop variant. Both use rootless Podman.
See the [AVC420 and window resizing guide](../native/AVC.md) and the
[earlier Webtop comparison](../native/BENCHMARK.md).

Run an **Omarchy 4.6.1 session** in one rootless Podman container alongside
[Fedora Dev](https://github.com/oso-gato/fedora-dev) on a
[bootstrapped host](https://github.com/oso-gato/fedora-bootstrap).
Webtop streams Hyprland to a browser through Selkies. Mesa llvmpipe renders
on the CPU without `/dev/dri`, a virtual GPU or a host display module.

The [4.6.1 session](upgrade46/README.md) uses the upstream shell, commands,
defaults and themes with Webtop's **4.5.0-3 Arch package base**, native
applications and wallpapers. The version command reports both. Rebuild to
upgrade. In-session package upgrades can overwrite these changes.

## Run

Run the following commands at the repository root. Use the non-root operator on x86-64. Start with 4 vCPUs and 8 GiB RAM
for interactive use. Reserve more headroom if Dev will be busy. The pinned
base image is about 2.9 GB compressed and the packaged desktop is about
7.8 GB unpacked. Source builds also need temporary space for the toolchain.

With the supplied OCI archive and checksum at the repository root

```sh
sha256sum -c fedora-desktop-4.6.1.oci.tar.sha256
podman load -i fedora-desktop-4.6.1.oci.tar
podman tag be5c8ec284f3 localhost/fedora-desktop:4.6.1-cpu
./run.sh webtop
```

For a source build, run `./run.sh webtop build` then `./run.sh webtop`. The launcher
also builds automatically when the local image is missing. `./run.sh webtop pull`
downloads just the pinned base. The build compiles inside a separate image
stage, with two parallel compiler jobs by default. Set `JOBS=1` to conserve
RAM. Reuse the resulting image while iterating.

Choose a unique web password at the hidden prompt. Podman injects the secret
into the container environment. Applications inside the desktop can access
it. The desktop account has container-local sudo. Keep port 3000 bound to
loopback. On your own computer connect through Tailscale

```sh
ssh -N -L 3000:127.0.0.1:3000 core@YOUR_TAILSCALE_HOST
```

Open [localhost:3000](http://localhost:3000) as `desktop`. Click inside the
stream and press **Alt+Enter** for a terminal or **Alt+Space** for the menu.
The initial display is 1280×720 at scale 1. CPU rendering prioritizes
accessibility over high frame rates. System hardware controls such as Wi-Fi,
Bluetooth and power management may be unavailable inside a container.

## Validate and maintain

- `./run.sh webtop check` verifies HTTP 401 and 200, the session version, no DRM
  device, the patched allocator in the compositor, Mesa's llvmpipe renderer,
  a live output, Hyprland configuration and an Omarchy shell response.
- In an isolated desktop session, test real browser input too. On a test
  workstation with Playwright, Chromium and Tesseract already available,
  run `CHROMIUM=/usr/bin/chromium node tests/browser.cjs < PASSWORD_FILE`
  through the tunnel. The test opens a terminal, types a calculation and
  reads the result from a browser screenshot. Use a private working directory
  for `desktop.png` and `terminal.png`. The test assumes a US keyboard layout.
- Use `podman stop fedora-desktop` and `./run.sh webtop` to restart. The named
  volume `fedora-desktop-config` preserves the profile. For replacement,
  back up that volume, stop and rename the previous container, and launch
  the new tagged image. Keep the previous image and profile snapshot for
  rollback. Never share a live profile between simultaneous sessions.
- The [host validation service](https://github.com/oso-gato/fedora-bootstrap/blob/main/CHECKS.md)
  checks the deployed image ID and calls the installed health check.
  Browser evidence is separate.

## Why Webtop

[Webtop OS](https://github.com/joshyorko/webtop-os/tree/7a8cb8875bcb18186fdfc2c9615ead043a8baafa)
already provides a Podman-compatible image, browser authentication,
Wayland streaming and profile initialization. [Omanywhere](https://github.com/cbyrd01/omanywhere)
can use host VKMS. [Domarchy](https://github.com/overthinkinglabs/domarchy)
requires a VM. [DigitalOcean's Droplet](https://github.com/digitalocean/droplet-1-clicks/blob/a7d48c1f39cbc7894c02df59bb7629c2651d676a/omarchy-arch/listing.md)
uses a virtual display and native RDP. We applied its remote shortcuts
and scale settings and kept browser delivery. This avoids opening an RDP
port or installing a display driver on the host.

The unmodified Webtop login page worked without a GPU, but Hyprland stopped
with `no allocator available`. This build patches Aquamarine 0.15.1 and
Hyprland 0.56.2. The patches adapt
[Tim Sonner's software renderer](https://github.com/timsonner/aquamarine-swrender/tree/a447f47f2e921bb780763c3c7a5e18f17b7bd317)
and add a nested Wayland path. A surfaceless EGL context draws frames,
then pixel readback fills shared-memory buffers for Webtop. The build
pins the base by digest, compiler inputs by commit and the session by
upstream release checksum. The community image is an explicit trust
dependency. Its digest cannot establish the provenance of every included
package. Keep host homes, Podman sockets and credentials out of the desktop.

## Tested scope

The supplied archive contains the pinned base plus a separately assembled
layer from the compiled binaries and session files. Tested the OCI layout
with Podman 6.2.1 inside an isolated Linux lab, a persistent config volume
and no DRM device. The lab used a local socket relay in place of the SSH
tunnel. Chromium displayed 4.6.1 and llvmpipe (LLVM 23.1.5). The terminal
returned `cpu-test-2091` from `echo cpu-test-$((123*17))` before and after
restart. The host probe passed for the matching image. A full source
Containerfile rebuild, the VPS's SELinux policy, network performance and
Tailscale access still need verification on the deployment target.
