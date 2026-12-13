# Omarchy 4.6.1 desktop session

`prepare.sh` fetches the [v4.6.1 release](https://github.com/omacom/omarchy/tree/9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c)
once per build. It verifies the commit and the complete Git archive against
the SHA-256 in the [publisher's package recipe](https://github.com/omacom/omarchy-pkgs/blob/520bc783a87f84e296fd46812613768b76124c35/pkgbuilds/omarchy/PKGBUILD).
The image build runs `install.sh` against that staged release. It installs
the Quickshell desktop, Hyprland defaults, themes, app definitions, icons
and commands. It preserves Webtop's wallpapers, user profile seed and
Selkies session startup. Existing home directories are left alone.

This is a source-built session on Webtop's 4.5.0-3 Arch package base.
The official Omarchy package also pulls in a boot stack, version-matched
system settings and separate theme assets. The container keeps its native
packages and Hyprland ABI. `omarchy-version` reports both versions.
`pacman -Q omarchy` reports only the base package. Rebuild the image to
update it. In-session package upgrades could overwrite the session files.

## Container adaptations

- The renderer probe uses surfaceless EGL when there is no DRM node. This
  lets [Omarchy's CPU defaults](https://github.com/omacom/omarchy/blob/9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c/default/hypr/software-rendering.lua)
  turn off blur, shadows and animations. The probe checks Mesa independently
  of the streamed desktop, so also open a terminal in the browser.
- Following [DigitalOcean's remote keybindings](https://github.com/digitalocean/droplet-1-clicks/blob/a7d48c1f39cbc7894c02df59bb7629c2651d676a/omarchy-arch/scripts/030-optimize.sh#L104-L128),
  Alt+Enter opens a terminal and Alt+Space opens the menu, replacing the
  optional dictation shortcut. The original Super shortcuts still work.
- File management, file selection and media use Webtop's Nautilus, GTK
  portal, imv and mpv. Browser and PDF defaults use Chromium and Evince.
  Download and recording notifications omit the unavailable Omacut action.
  The full 4.6 native app collection and machine provisioning are outside
  this desktop session.
