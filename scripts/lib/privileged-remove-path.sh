#!/usr/bin/env bash
set -euo pipefail

# Root-side cleanup helper. Everything the uninstaller may remove or edit is named here, so
# this allowlist is the single policy for root-side cleanup.
#
#   privileged-remove-path.sh --mode remove [--recursive] -- <path>
#   privileged-remove-path.sh --mode rmdir-if-empty -- <path>
#   privileged-remove-path.sh --mode contains --needle <line> -- <path>
#   privileged-remove-path.sh --mode edit-ccache -- <path>

mode="" needle="" recursive=0
while (($# > 0)); do
    case "$1" in
        --mode) mode="${2:-}"; shift 2 ;;
        --needle) needle="${2:-}"; shift 2 ;;
        --recursive) recursive=1; shift ;;
        --) shift; break ;;
        *) exit 1 ;;
    esac
done
(($# == 1)) || exit 1
path="$1"

[[ "$mode" == remove || "$mode" == rmdir-if-empty || "$mode" == contains || "$mode" == edit-ccache ]] || exit 1
case "$path" in
    ""|/|*/.|*/..|*/./*|*/../*|*//*) exit 1 ;;
esac

allowed_paths=(
    /etc/keyd
    /etc/keyd/quickshell.conf
    /etc/udev/rules.d/70-uinput.rules
    /etc/udev/rules.d/80-uinput.rules
    /etc/sudoers.d/ydotoold-nopasswd
    /etc/sudoers.d/caelestia-sddm-sync
    /etc/sddm.conf.d/caelestia.conf
    /etc/sddm.conf.d/zz-caelestia.conf
    /etc/pam.d/kde-face
    /etc/yum.repos.d/home:luisbocanegra.repo
    /usr/share/sddm/themes/caelestia
    /usr/share/fonts/caelestia
    /usr/local/bin/caelestia-greeter-sync
    /usr/local/bin/sass
    /usr/local/bin/qdbus6
    /usr/local/bin/caelestia
    /usr/local/bin/wl-clip-persist
    /usr/local/bin/gpu-screen-recorder
    /usr/lib/caelestia
    /usr/share/kwin/shaders/shapecorners.frag
    /usr/share/kwin/shaders/shapecorners_core.frag
    /var/lib/plasmalogin/wallpapers/caelestia
    /var/lib/plasmalogin/.config/kdeglobals
    /var/lib/plasmalogin/.config/plasmarc
    /var/lib/plasmalogin/.config/kxkbrc
    /var/lib/plasmalogin/.config/kcminputrc
    /var/lib/plasmalogin/.config/plasma-localerc
)

path_is_allowed() {
    local candidate="$1" entry
    case "$candidate" in
        /usr/share/locale/*/LC_MESSAGES/kcmcorners.mo) return 0 ;;
        /var/lib/plasmalogin/.local/share/color-schemes/Matugen*.colors) return 0 ;;
    esac
    # KWin effects live under whichever Qt6 plugin root the distro uses.
    for entry in "${allowed_paths[@]}"; do
        [[ "$candidate" == "$entry" ]] && return 0
    done
    case "$candidate" in
        /usr/lib/qt6/plugins/* | /usr/lib64/qt6/plugins/* | /usr/local/lib/qt6/plugins/* | /usr/local/lib64/qt6/plugins/* | /usr/lib/x86_64-linux-gnu/qt6/plugins/* | /usr/lib/aarch64-linux-gnu/qt6/plugins/* | /usr/lib/arm-linux-gnueabihf/qt6/plugins/*)
            case "$candidate" in
                */kwin/effects/plugins/kwin_workspace_tracker.so | */kwin/effects/plugins/kwin4_effect_shapecorners.so | */kwin/effects/configs/kwin_shapecorners_config.so)
                    return 0
                    ;;
            esac
            ;;
    esac
    return 1
}

path_is_allowed_for_mode() {
    local candidate="$1" candidate_mode="$2"
    if [[ "$candidate_mode" == edit-ccache ]]; then
        [[ "$candidate" == /etc/makepkg.conf ]]
    else
        path_is_allowed "$candidate"
    fi
}

path_is_allowed_for_mode "$path" "$mode" || exit 1

# The parent chain may contain distribution symlinks (e.g. /usr/lib64 -> lib on Arch),
# but the chain must be directories and the resolved location must still be allowlisted,
# so a planted link cannot retarget the operation somewhere the allowlist never accepted.
parent_components_are_directories() {
    local target="$1" part prefix="" parts=()
    [[ "$target" == /* && "$target" != *//* && "$target" != */. && "$target" != */.. ]] || return 1
    IFS=/ read -ra parts <<< "$target"
    for part in "${parts[@]}"; do
        [[ -n "$part" ]] || continue
        [[ "$part" != "." && "$part" != ".." ]] || return 1
        prefix="$prefix/$part"
        [[ -d "$prefix" ]] || return 1
    done
    return 0
}

parent="${path%/*}"
[[ -n "$parent" ]] || exit 1
parent_components_are_directories "$parent" || exit 1
resolved_parent="$(realpath -e -- "$parent" 2>/dev/null)" || exit 1
[[ -d "$resolved_parent" ]] || exit 1
path_is_allowed_for_mode "$resolved_parent/${path##*/}" "$mode" || exit 1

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

if [[ "$mode" == rmdir-if-empty ]]; then
    [[ ! -L "$path" ]] || exit 1
    if [[ ! -e "$path" ]]; then
        exit 0
    fi
    [[ -d "$path" ]] || exit 1
    rmdir --ignore-fail-on-non-empty -- "$path" 2>/dev/null
    exit $?
fi

if [[ ! -e "$path" && ! -L "$path" ]]; then
    exit 0
fi
if [[ "$recursive" -eq 1 ]]; then
    [[ ! -L "$path" && -d "$path" ]] || exit 1
    [[ -z "$(find "$path" -type l -print -quit 2>/dev/null)" ]] || exit 1
    rm -rf --one-file-system -- "$path"
else
    [[ -f "$path" || -L "$path" ]] || exit 1
    rm -f -- "$path"
fi
