#!/usr/bin/env bash
set -euo pipefail
cd /src
export PATH=/opt/native/bin:$PATH PKG_CONFIG_PATH=/opt/native/lib/pkgconfig CMAKE_PREFIX_PATH=/opt/native
export CMAKE_BUILD_PARALLEL_LEVEL=${JOBS:-2}
cmake -S hyprwayland-scanner -B /build/scanner -DCMAKE_INSTALL_PREFIX=/opt/native
cmake --build /build/scanner --target install
cmake -S aquamarine -B /build/aq -DCMAKE_INSTALL_PREFIX=/opt/native -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build /build/aq --target install
cmake -S Hyprland -B /build/hypr -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON -DCMAKE_INSTALL_RPATH=/opt/native/lib -DFETCHCONTENT_SOURCE_DIR_GLAZE=/src/glaze -DBUILD_TESTING=OFF
cmake --build /build/hypr --target Hyprland
install -m755 /build/hypr/Hyprland /opt/native/bin/Hyprland
