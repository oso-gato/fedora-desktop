#!/usr/bin/env bash
# Build the Qt shell against this image's Qt using the Omarchy maintainers' fixes.
set -euo pipefail
cd /src
git init -q packages
git -C packages fetch -q --depth=1 https://github.com/omacom/omarchy-pkgs.git 2110457d2b3a3fc16a21d65ad10880a130bed9c5
git -C packages checkout -q FETCH_HEAD -- pkgbuilds/quickshell
git init -q qs
git -C qs fetch -q --depth=1 https://github.com/quickshell-mirror/quickshell.git 2b4501a282689792b62e94f3fb30d8f512324fe6
git -C qs checkout -q --detach FETCH_HEAD
cd qs
for patch in load_qtquick_611 quickshell-layershell-cursor quickshell-async-powerprofiles; do
    git apply "../packages/pkgbuilds/quickshell/$patch.patch"
done
cmake -G Ninja -B build -DCMAKE_BUILD_TYPE=Release -DCRASH_REPORTER=OFF \
    -DCMAKE_INSTALL_PREFIX=/usr -DINSTALL_QML_PREFIX=lib/qt6/qml
cmake --build build -j "${JOBS:-2}"
DESTDIR=/qs cmake --install build
install -Dm644 LICENSE /qs/usr/share/licenses/quickshell/LICENSE
