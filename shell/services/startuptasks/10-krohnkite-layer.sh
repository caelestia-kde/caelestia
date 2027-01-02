#!/usr/bin/env bash
# Keep Krohnkite tiled windows on the Normal layer when the user has not
# explicitly configured tiledWindowsLayer, preventing desktop widgets
# (WlrLayer.Bottom / BelowLayer) from rendering above tiled windows.
set -euo pipefail

current="$(kreadconfig6 --file kwinrc --group Script-krohnkite --key tiledWindowsLayer 2>/dev/null || true)"
if [[ -z "$current" ]]; then
    kwriteconfig6 --file kwinrc --group Script-krohnkite --key tiledWindowsLayer 1
    exit 3
fi
exit 0
