#!/usr/bin/env bash
if [[ -z "${CAELESTIA_ROOT_HELPER_SOURCED:-}" ]]; then
CAELESTIA_ROOT_HELPER_SOURCED=1

privileged_helper_dir() {
    printf '%s\n' /usr/lib/caelestia/scripts
}

install_privileged_helper() {
    local src="$1" dest_dir name dest

    regular_file "$src" || return 1
    name="$(basename -- "$src")"
    dest_dir="$(privileged_helper_dir)"
    dest="$dest_dir/$name"

    caelestia_sudo install -d -m 0755 -o root -g root "$dest_dir" || return 1
    privileged_copy_file "$src" "$dest" 0755 || return 1

    printf '%s\n' "$dest"
}

privileged_helper_script() {
    local name="${1:-privileged-remove-path.sh}" root script
    root="${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
    script="$root/scripts/lib/$name"
    regular_file "$script" || return 1
    printf '%s\n' "$script"
}

# Runs the root-side cleanup helper. The helper owns its own allowlist; this function only
# resolves which copy to run and hands it the mode and the path.
# When the installation placed a trusted copy of the helper under root ownership, that copy
# is used; otherwise the bundle's copy is the only one available. A mediated sudo keeps the
# authorizer's trusted script chain.
caelestia_run_root_helper() {
    local mode="${1:-remove}" needle="" recursive=0 path script trusted
    shift || true
    case "$mode" in
        remove)
            path="${1:-}"
            recursive="${2:-0}"
            ;;
        rmdir-if-empty)
            path="${1:-}"
            ;;
        contains)
            needle="${1:-}"
            path="${2:-}"
            ;;
        edit-ccache)
            path="${1:-}"
            ;;
        *)
            return 1
            ;;
    esac
    [[ -n "$path" ]] || return 1
    trusted="$(privileged_helper_dir)/privileged-remove-path.sh"
    if [[ -f "$trusted" ]] && caelestia_trusted_executable "$trusted"; then
        script="$trusted"
    else
        script="$(privileged_helper_script privileged-remove-path.sh)" || return 1
    fi
    local -a args=(--mode "$mode")
    case "$mode" in
        contains) args+=(--needle "$needle") ;;
        remove) [[ "$recursive" == "1" ]] && args+=(--recursive) ;;
        *) ;;
    esac
    args+=(-- "$path")
    if caelestia_sudo_is_mediated; then
        caelestia_run_trusted_script "$script" "${args[@]}"
    else
        caelestia_sudo bash "$script" "${args[@]}"
    fi
}

fi
