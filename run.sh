#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
# The original browser-only comparison remains a separate, explicit choice.
if [[ ${1:-} == webtop ]]; then shift; exec ./webtop/run.sh "$@"; fi
exec ./native/run.sh "$@"
