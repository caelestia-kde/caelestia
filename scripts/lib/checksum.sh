#!/usr/bin/env bash
# Content checksum for a deployed config, shared by the deploy step that writes the stamp
# and the uninstaller that reads it back.
if [[ -z "${CAELESTIA_CHECKSUM_SOURCED:-}" ]]; then
CAELESTIA_CHECKSUM_SOURCED=1

config_checksum() {
    local path="$1"

    if [[ ! -e "$path" ]]; then
        printf 'missing\n'
        return
    fi

    if [[ -d "$path" ]]; then
        (
            cd "$path" || exit 1
            find . -type f -print0 | sort -z | while IFS= read -r -d '' file; do
                sha256sum "$file"
            done
        ) | sha256sum | awk '{print $1}'
    else
        sha256sum "$path" | awk '{print $1}'
    fi
}

deployed_cache_dir() {
    printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/deployed"
}

# The stamp path for a deployed label. Deploy steps write it and the uninstaller reads it
# back; both derive the path through this helper so the two sides cannot drift.
deployed_stamp_path() {
    local label="$1"
    printf '%s/%s.sha256\n' "$(deployed_cache_dir)" "$label"
}

# Stable label for an optional component target, shared by the deploy step that writes the
# stamp and the uninstaller that removes the file.
optional_label() {
    local target="$1" label
    [[ "$target" == "$HOME/"* ]] || return 1
    label="optional_${target#"$HOME"/}"
    printf '%s\n' "${label//\//_}"
}

fi
