#!/usr/bin/env bash
set -euo pipefail
cd /src
fetch() {
    git init -q "$1"
    git -C "$1" fetch -q --depth=1 "https://github.com/$2.git" "$3"
    git -C "$1" checkout -q --detach FETCH_HEAD
    test "$(git -C "$1" rev-parse HEAD)" = "$3"
}
fetch hyprwayland-scanner hyprwm/hyprwayland-scanner 8878ccd08042c994c55bf9dcf07ad1bf89c44530
fetch glaze stephenberry/glaze b518eec7a22e56ffa238b072c07f47efa7cea97f
fetch aquamarine hyprwm/aquamarine f31c47a1b9d300847d8fc3108ad959448103dfc1
fetch Hyprland hyprwm/Hyprland efb50993780079460b0cbed1363e2166a2de1d9f
git -C Hyprland submodule update --init --depth 1 subprojects/udis86 subprojects/hyprland-protocols
git -C aquamarine apply /recipe/aquamarine.patch
git -C Hyprland apply /recipe/hyprland.patch

fetch omarchy omacom/omarchy 9cf54d3968224fa84cb3e8e8c326b62a0f6f4a6c
# Omarchy 4.6.1, checksum from the publisher's PKGBUILD.
git -C omarchy -c tar.umask=0002 archive HEAD |
    sha256sum -c <(echo '90752fed7c5a918958c990728781086a3cf78473b721f8e6f74e4af7cf8b1ab6  -')
dest=/opt/native/omarchy
mkdir -p "$dest"
git -C omarchy archive HEAD applications bin config default icons shell themes icon.png icon.txt logo.svg logo.txt LICENSE | tar -x -C "$dest"
printf '#!/bin/sh\necho "4.6.1 (source session)"\n' > "$dest/bin/omarchy-version"
fetch backgrounds omacom/omarchy-themes-backgrounds 9296ce85bd77913e15ec20176d72e6d57d698295
install -m644 backgrounds/tokyo-night/0-liftoff.webp /opt/native/background.webp

fetch rdp MuNeNICK/hypr-rdp 55f57ef5643560fcfed9ccdeef4d7689507b49e3
bash /recipe/fetch-rdp.sh
install -Dm755 hypr-rdp /opt/native/bin/hypr-rdp
for src in aquamarine Hyprland backgrounds rdp glaze hyprwayland-scanner \
           Hyprland/subprojects/udis86 Hyprland/subprojects/hyprland-protocols; do
    install -Dm644 "$src/LICENSE" "/opt/native/licenses/$src/LICENSE"
done
