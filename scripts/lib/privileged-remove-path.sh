#!/usr/bin/env bash
set -euo pipefail

mode="remove"
expected=""
if [[ "${1:-}" == "--contains" ]]; then
    mode="contains"
    expected="${2:-}"
    shift 2
elif [[ "${1:-}" == "--edit-ccache" ]]; then
    mode="edit-ccache"
    shift 2
fi
path="${1:-}"
recursive="${2:-0}"

case "$path" in
    ""|/|*/.|*/..|*/./*|*/../*) exit 1 ;;
esac
case "$path" in
    /etc/*|/usr/*) ;;
    /var/lib/plasmalogin/*)
        [[ "$path" == /var/lib/plasmalogin/wallpapers/caelestia ||
            "$path" == /var/lib/plasmalogin/.config/kdeglobals ||
            "$path" == /var/lib/plasmalogin/.config/plasmarc ||
            "$path" == /var/lib/plasmalogin/.config/kxkbrc ||
            "$path" == /var/lib/plasmalogin/.config/kcminputrc ||
            "$path" == /var/lib/plasmalogin/.config/plasma-localerc ||
            "$path" == /var/lib/plasmalogin/.local/share/color-schemes/Matugen*.colors ]] || exit 1
        ;;
    *) exit 1 ;;
esac
[[ "$recursive" == "0" || "$recursive" == "1" ]] || exit 1

path_components_are_safe() {
    local path="$1" part prefix="" parts=()
    [[ "$path" == /* && "$path" != *//* ]] || return 1
    IFS=/ read -ra parts <<< "$path"
    for part in "${parts[@]}"; do
        [[ -n "$part" ]] || continue
        [[ "$part" != "." && "$part" != ".." ]] || return 1
        prefix="$prefix/$part"
        if [[ "$prefix" == "$path" ]]; then
            return 0
        fi
        [[ -L "$prefix" ]] && return 1
        [[ -d "$prefix" ]] || return 1
    done
    return 1
}

path_components_are_safe "$path" || exit 1
if [[ "$mode" == "contains" ]]; then
    [[ -f "$path" && ! -L "$path" ]] || exit 1
    grep -Fqx -- "$expected" "$path" 2>/dev/null
    exit $?
fi
if [[ "$mode" == "edit-ccache" ]]; then
    [[ "$path" == /etc/makepkg.conf && -f "$path" && ! -L "$path" ]] || exit 1
    tmp="$(mktemp -- "${path%/*}/.caelestia.XXXXXX")" || exit 1
    trap 'rm -f -- "$tmp"' EXIT
    if ! sed 's/\(^\|[[:space:]]\)ccache\([[:space:]]\|$\)/\1!ccache\2/' "$path" > "$tmp"; then
        exit 1
    fi
    chmod --reference="$path" "$tmp"
    mv -f -- "$tmp" "$path"
    trap - EXIT
    exit 0
fi
if [[ ! -e "$path" && ! -L "$path" ]]; then
    exit 0
fi
[[ ! -L "$path" ]] || exit 1
if [[ "$recursive" == "1" ]]; then
    [[ -d "$path" ]] || exit 1
    [[ -z "$(find "$path" -type l -print -quit 2>/dev/null)" ]] || exit 1
    rm -rf --one-file-system -- "$path"
else
    [[ -f "$path" ]] || exit 1
    rm -f -- "$path"
fi
