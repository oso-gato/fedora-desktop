#!/usr/bin/env bash
# Stage the release once in a disposable build directory. No upstream hooks run.
set -euo pipefail
dest=${1:?Usage: prepare.sh NEW_OUTPUT_DIRECTORY}
release=v4.6.1
commit=9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c
# omacom/omarchy-pkgs 520bc783a87f84e296fd46812613768b76124c35, pkgbuilds/omarchy/PKGBUILD
sha256=90752fed7c5a918958c990728781086a3cf78473b721f8e6f74e4af7cf8b1ab6

umask 022
mkdir "$dest"
source_dir=$(mktemp -d "$dest/.source.XXXXXXXX")
trap 'rm -rf -- "$source_dir"' EXIT
git clone -q --bare --depth 1 --branch "$release" https://github.com/omacom/omarchy.git "$source_dir"
test "$(git -C "$source_dir" rev-parse HEAD)" = "$commit"
git -C "$source_dir" -c tar.umask=0002 archive "$commit" | sha256sum -c <(echo "$sha256  -")

# Use the release session files. The base image supplies native binaries,
# profile initialization, the browser transport and separate wallpaper assets.
git -C "$source_dir" archive "$commit" applications bin config default icons install migrations \
    shell themes icon.png icon.txt logo.svg logo.txt LICENSE | tar -x -C "$dest"
printf '%s\n' "${release#v}" > "$dest/version"

# Remote viewers often intercept Super. Rebind after the optional dictation keys.
cat >> "$dest/default/hypr/omarchy.lua" <<'LUA'

if _G.omarchy_default_bindings ~= false then
  o.bind("ALT + RETURN", "Terminal", o.launch_terminal())
  o.rebind("ALT + SPACE", "Omarchy menu", { menu = "root" })
end
LUA

# Preserve the real package version and identify the active desktop session.
# shellcheck disable=SC2016 # Expand during desktop startup.
sed -i 's|^echo "$version"$|echo "$(<"$omarchy_path/version") (Webtop session, base package $version)"|' "$dest/bin/omarchy-version"

# With no DRM node, ask the same surfaceless Mesa backend as the compositor.
# Keep the normal GBM probe for sessions that actually hold a device.
sed -i '
  /^EGL_PLATFORM_GBM_KHR =/a EGL_PLATFORM_SURFACELESS_MESA = 0x31DD
  s/fd = os.open(node,/fd = os.open(node or os.devnull,/
  s/device = gbm.gbm_create_device(fd)$/device = gbm.gbm_create_device(fd) if node else None/
  s/^        if not device:/        if node and not device:/
  s/eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, device/eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR if node else EGL_PLATFORM_SURFACELESS_MESA, device/
  /^    if not node:$/,+1d
' "$dest/bin/omarchy-hw-software-rendering"
