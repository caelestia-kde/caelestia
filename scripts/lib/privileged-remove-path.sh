#!/usr/bin/env bash
set -euo pipefail

# Root-side cleanup helper. Every invocation names its mode and its authorization class
# explicitly, so the allowlist below is the only policy in this file.
#
#   privileged-remove-path.sh --mode remove --class etc|usr|plasmalogin [--recursive] -- <path>
#   privileged-remove-path.sh --mode contains --class etc|usr|plasmalogin --needle <line> -- <path>
#   privileged-remove-path.sh --mode edit-ccache --class etc -- <path>

mode="" class="" needle="" recursive=0
while (($# > 0)); do
    case "$1" in
        --mode) mode="${2:-}"; shift 2 ;;
        --class) class="${2:-}"; shift 2 ;;
        --needle) needle="${2:-}"; shift 2 ;;
        --recursive) recursive=1; shift ;;
        --) shift; break ;;
        *) exit 1 ;;
    esac
done
(($# == 1)) || exit 1
path="$1"

[[ "$mode" == remove || "$mode" == contains || "$mode" == edit-ccache ]] || exit 1
case "$path" in
    ""|/|*/.|*/..|*/./*|*/../*|*//*) exit 1 ;;
esac

# The authorization classes mirror the paths the uninstaller is allowed to touch. Anything
# outside them is a hard refusal, not a warning.
authorize_path() {
    local path="$1" class="$2"
    case "$class" in
        etc)
            [[ "$path" == /etc/* && "$path" != /etc && "$path" != /etc/ ]] ;;
        usr)
            [[ "$path" == /usr/* && "$path" != /usr && "$path" != /usr/ ]] ;;
        plasmalogin)
            [[ "$path" == /var/lib/plasmalogin/wallpapers/caelestia ||
                "$path" == /var/lib/plasmalogin/.config/kdeglobals ||
                "$path" == /var/lib/plasmalogin/.config/plasmarc ||
                "$path" == /var/lib/plasmalogin/.config/kxkbrc ||
                "$path" == /var/lib/plasmalogin/.config/kcminputrc ||
                "$path" == /var/lib/plasmalogin/.config/plasma-localerc ]]
            ;;
        *) return 1 ;;
    esac
}

# /etc/makepkg.conf is the one file the helper edits rather than deletes.
if [[ "$mode" == edit-ccache ]]; then
    [[ "$class" == etc && "$path" == /etc/makepkg.conf ]] || exit 1
fi
authorize_path "$path" "$class" || exit 1

# The path's parent components must be real, non-symlinked directories so a planted link
# cannot retarget the operation outside what authorize_path accepted.
path_components_are_safe() {
    local target="$1" part prefix="" parts=()
    [[ "$target" == /* && "$target" != *//* && "$target" != */. && "$target" != */.. ]] || return 1
    IFS=/ read -ra parts <<< "$target"
    for part in "${parts[@]}"; do
        [[ -n "$part" ]] || continue
        [[ "$part" != "." && "$part" != ".." ]] || return 1
        prefix="$prefix/$part"
        [[ "$prefix" == "$target" ]] && return 0
        [[ -L "$prefix" ]] && return 1
        [[ -d "$prefix" ]] || return 1
    done
    return 1
}

parent="${path%/*}"
[[ -n "$parent" ]] || exit 1
path_components_are_safe "$parent" || exit 1

if [[ "$mode" == contains ]]; then
    [[ -n "$needle" && -f "$path" && ! -L "$path" ]] || exit 1
    grep -Fqx -- "$needle" "$path" 2>/dev/null
    exit $?
fi

if [[ "$mode" == edit-ccache ]]; then
    [[ -f "$path" && ! -L "$path" ]] || exit 1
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
if [[ "$recursive" -eq 1 ]]; then
    [[ -d "$path" ]] || exit 1
    [[ -z "$(find "$path" -type l -print -quit 2>/dev/null)" ]] || exit 1
    rm -rf --one-file-system -- "$path"
else
    [[ -f "$path" ]] || exit 1
    rm -f -- "$path"
fi