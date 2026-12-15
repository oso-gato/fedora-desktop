#!/usr/bin/env bash
set -euo pipefail
# DigitalOcean omarchy-arch/scripts/020-remote-desktop.sh at a7d48c1f39cbc7894c02df59bb7629c2651d676a
archive=hypr-rdp-v0.1.10-x86_64-linux.tar.gz
curl --proto '=https' --proto-redir '=https' --retry 3 --max-time 300 -fsSL \
    "https://github.com/MuNeNICK/hypr-rdp/releases/download/v0.1.10/$archive" -o "$archive"
echo "ec3ddb067d3d9de5eee1ae167a55f26826749642cad0b545483a671dac434e3c  $archive" | sha256sum -c -
tar --no-same-owner -xzf "$archive" hypr-rdp
