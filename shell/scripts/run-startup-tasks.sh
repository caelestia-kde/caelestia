#!/usr/bin/env bash
# Runs the startup tasks once and records the ones that finished.
#
# A task reports its outcome with its exit code: 0 for done, 3 for done and KWin
# needs reconfiguring, anything else for not done, so the task runs again on the
# next start. This script exits 1 when a task asked for the reconfigure.
set -uo pipefail

if [[ $# -lt 2 ]]; then
    echo "usage: $0 <tasks-dir> <scripts-dir>" >&2
    exit 2
fi

TASKS_DIR="$1"
SCRIPTS_DIR="$2"
export SCRIPTS_DIR

STATE_FILE="$HOME/.local/share/caelestia/state/startup_tasks.txt"
mkdir -p "$(dirname "$STATE_FILE")"
touch "$STATE_FILE"

TASKS=(
    "01-magic-lamp"
    "02-krohnkite-setup"
    "03-wallpaper-fill"
    "04-stale-font-families"
    "05-matugen"
    "06-kde-desktop-mode"
    "07-export-plasma-config"
    "08-skwd-wall-hook"
    "09-skwd-drawing-pack"
    "10-krohnkite-layer"
)

MODIFIED=false

for script_name in "${TASKS[@]}"; do
    script="$TASKS_DIR/$script_name.sh"
    [[ -f "$script" ]] || continue
    grep -qxF "$script_name" "$STATE_FILE" && continue
    rc=0
    bash "$script" || rc=$?
    case "$rc" in
        0) echo "$script_name" >> "$STATE_FILE" ;;
        3) MODIFIED=true
           echo "$script_name" >> "$STATE_FILE" ;;
        *) ;; # not done: the next start tries again
    esac
done

if [[ "$MODIFIED" == "true" ]]; then
    exit 1
fi
exit 0
