# Omarchy on a Fedora VPS

I interpreted “Omachi” as [Omarchy](https://github.com/omacom/omarchy).
The host stays on Fedora. The desktop runs Arch Linux, Hyprland and the
Omarchy shell inside [Webtop OS](https://github.com/joshyorko/webtop-os/tree/7a8cb8875bcb18186fdfc2c9615ead043a8baafa),
a community image that streams the session to a browser through Selkies.
The launcher pins the linux/amd64 manifest from that revision. The download
is about 2.9 GB compressed. Allow extra space for extraction.

**Check the VPS first.** Run `ls -l /dev/dri/renderD*` as the operator.
You can pull the image on any x86-64 VPS. To start it you need a usable
DRM render node from a supported GPU or virtual GPU.

## Run as the bootstrap operator

```sh
./run.sh pull       # optional download only
./run.sh            # prompts for a web password on first use
podman logs fedora-desktop
podman healthcheck run fedora-desktop
```

On your own computer, run `ssh -N -L 3000:127.0.0.1:3000 core@YOUR_TAILSCALE_HOST`.
Open [localhost:3000](http://localhost:3000) and sign in as `desktop`.
Keep the port on loopback. The desktop user has sudo inside the container.
Podman supplies the password as a runtime environment secret. Use a unique
password and trust only the desktop's own applications with it.

The named volume `fedora-desktop-config` holds the profile. Use `podman stop
fedora-desktop` to stop and `./run.sh` to resume. To change the image, back
up the profile and remove the stopped container before running the updated
launcher. Pulling alone does not replace an existing container.

## What to verify on the VPS

Upstream recommends a DRM render node. The launcher passes one accessible
render node using crun's keep-groups option. Check device permissions and
SELinux policy if access fails. In an isolated rootless Docker
test of the image filesystem with no DRM device, Omarchy 4.5.0 was installed
and the web service returned HTTP 401 without credentials and 200 after
login. Hyprland 0.56.2 still crashed with `no allocator available`. The
launcher therefore checks for the device before starting a new desktop.
Native Podman and a GPU-backed session still need a live test. Check for Hyprland, then confirm
you can open a terminal in the browser. Inspect
`podman exec fedora-desktop tail /config/.local/state/omarchy/logs/hyprland.log`
on failure. A VPS with a supported virtual GPU may be needed.

## Why this image

- [Webtop OS](https://github.com/joshyorko/webtop-os/blob/7a8cb8875bcb18186fdfc2c9615ead043a8baafa/compose.yaml) publishes a ready-to-pull OCI image and documents Podman Compose. It adapts desktop startup for containers.
- [Omanywhere](https://github.com/cbyrd01/omanywhere) runs stock Omarchy with systemd and Gliff over SSH, including a CPU-only path with a host VKMS card. It requires a local build.
- [Domarchy](https://github.com/overthinkinglabs/domarchy) runs a VM with an interactive installer inside Docker. That adds a virtualization requirement.

The previous desktop is preserved on [superseded](https://github.com/oso-gato/fedora-desktop/tree/superseded).
