#!/usr/bin/env bash
set -euo pipefail
# DigitalOcean omarchy-arch/scripts/020-remote-desktop.sh at a7d48c1f39cbc7894c02df59bb7629c2651d676a
archive=hypr-rdp-v0.1.6-x86_64-linux.tar.gz
curl --retry 3 -fsSL "https://github.com/MuNeNICK/hypr-rdp/releases/download/v0.1.6/$archive" -o "$archive"
echo "f6f52a4683c6a6aae7543a13dbe445e7494e4e77a0e2e794a644740827ed304a  $archive" | sha256sum -c -
tar --no-same-owner -xzf "$archive" hypr-rdp
