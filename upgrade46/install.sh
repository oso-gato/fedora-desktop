#!/usr/bin/env bash
# Run only inside the pinned Webtop image at build time.
set -euo pipefail
test -f /defaults/omarchy-profile/.config/hypr/monitors.lua
test "$(cat /overlay/version)" = 4.6.1
cd /usr/share/omarchy
test -d themes/tokyo-night/backgrounds
# Replace complete directories so stale plugins and /usr/bin symlinks cannot
# leak through. Keep the base image wallpapers, now distributed separately.
rm -rf applications bin config default icons install migrations shell
cp -a --no-preserve=ownership --remove-destination /overlay/. .
echo 'a4b943244aa023c10f1af4dc933d86903e7b2adc2540326b9031f6b64a8608f2  shell/shell.qml' | sha256sum -c -
test -x bin/omarchy-hyprland-software-rendering
# Keep launchers and MIME handlers aligned with the pinned Webtop application set.
sed -i 's/\bfolio\b/nautilus/g' bin/omarchy-{launch-files,launch-files-cwd,theme-bg-install,install-gaming-retroarch} \
    shell/plugins/panels/dropbox/Service.qml
sed -i 's/"folio"/"org.gnome.Nautilus"/' config/omarchy/shell.json
sed -i 's/FileChooser=folio;gtk/FileChooser=gtk/' config/xdg-desktop-portal/hyprland-portals.conf
sed -i 's/=folio\./=org.gnome.Nautilus./; s/=google-chrome\./=chromium./; s/org.gnome.Papers/org.gnome.Evince/
        /^image\//s/=omaview\./=imv./; s/=omaview\./=mpv./' default/applications/mimeapps.list
sed -i 's/ omaview open / mpv /; /--action .* omacut /d' bin/omarchy-{capture-screenrecording,chromium-ytdlp-host}
# Webtop's session prepends /usr/share/omarchy/bin. Some helpers and podman
# exec use /usr/bin directly, so give both paths the same regular files.
cp -l --remove-destination bin/omarchy* /usr/bin/
test /usr/bin/omarchy-shell -ef bin/omarchy-shell
/usr/bin/omarchy-version
