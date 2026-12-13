#!/usr/bin/env bash
# Runs in a disposable Webtop build stage.
set -euo pipefail
cd /src
fetch() {
    git init -q "$1"
    git -C "$1" fetch -q --depth=1 "https://github.com/$2.git" "$3"
    git -C "$1" checkout -q --detach FETCH_HEAD
    test "$(git -C "$1" rev-parse HEAD)" = "$3"
}
fetch scanner hyprwm/hyprwayland-scanner 8878ccd08042c994c55bf9dcf07ad1bf89c44530
fetch glaze stephenberry/glaze b518eec7a22e56ffa238b072c07f47efa7cea97f
fetch aq15 hyprwm/aquamarine f31c47a1b9d300847d8fc3108ad959448103dfc1
fetch hypr hyprwm/Hyprland efb50993780079460b0cbed1363e2166a2de1d9f
git -C hypr submodule update --init --depth 1 subprojects/udis86 subprojects/hyprland-protocols
git -C aq15 apply /src/aq15.patch
git -C hypr apply /src/hypr.patch

export PATH=/opt/cpu/bin:$PATH PKG_CONFIG_PATH=/opt/cpu/lib/pkgconfig CMAKE_PREFIX_PATH=/opt/cpu
export CMAKE_BUILD_PARALLEL_LEVEL=${JOBS:-2}
cmake -S scanner -B /build/scanner -DCMAKE_INSTALL_PREFIX=/opt/cpu
cmake --build /build/scanner --target install
cmake -S aq15 -B /build/aq -DCMAKE_INSTALL_PREFIX=/opt/cpu -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /build/aq --target install
cmake -S hypr -B /build/hypr -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release \
    -DFETCHCONTENT_SOURCE_DIR_GLAZE=/src/glaze -DBUILD_TESTING=OFF
cmake --build /build/hypr --target Hyprland
install -Dm755 /build/hypr/Hyprland /bundle/Hyprland
install -Dm755 /opt/cpu/lib/libaquamarine.so.14 /bundle/libaquamarine.so.14
cmake -P /src/fix-path.cmake
