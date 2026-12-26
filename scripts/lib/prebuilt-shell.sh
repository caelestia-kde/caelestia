#!/usr/bin/env bash
if [[ -z "${CAELESTIA_PREBUILT_SHELL_SOURCED:-}" ]]; then
CAELESTIA_PREBUILT_SHELL_SOURCED=1

install_prebuilt_archive() {
    local archive="$1" listing="$2" home="$3" stage=""
    shift 3
    if (($# > 0)); then
        stage="$1"
        shift
    fi
    local -a mover=("$@")
    [[ -f "$archive" ]] || return 1
    [[ -f "$listing" ]] || return 1
    [[ -n "$home" && -d "$home" ]] || return 1
    (( ${#mover[@]} > 0 )) || mover=(install_prebuilt_archive_local)

    if [[ -z "$stage" ]]; then
        stage="$(mktemp -d)" || return 1
    else
        rm -rf -- "$stage" || return 1
        mkdir -p -- "$stage" || return 1
    fi

    if ! tar -C "$stage" -xzf "$archive" bin lib quickshell; then
        rm -rf -- "$stage"
        return 1
    fi

    if ! "${mover[@]}" "$stage" "$home" "$listing"; then
        rm -rf -- "$stage"
        return 1
    fi

    rm -rf -- "$stage"
    return 0
}

# The archive replaces only the entries Caelestia owns: the CLI wrappers it ships, its
# data tree, its QML modules and its shell config. Everything else in the user's
# ~/.local and ~/.config is left where it is.
_prebuilt_destination() {
    local home="$1" rel="$2"
    case "$rel" in
        quickshell/*) printf '%s\n' "$home/.config/$rel" ;;
        *) printf '%s\n' "$home/.local/$rel" ;;
    esac
}

_prebuilt_rollback_install() {
    local count="$1" i
    local -n _rollback_dests="$2" _rollback_backups="$3" _rollback_had="$4"
    for ((i = count - 1; i >= 0; i--)); do
        rm -rf -- "${_rollback_dests[i]}"
        if [[ "${_rollback_had[i]}" == 1 ]]; then
            mv -- "${_rollback_backups[i]}" "${_rollback_dests[i]}" || true
        fi
    done
}

install_prebuilt_archive_local() {
    local stage="$1" home="$2"
    local work="$home/.local/.caelestia-prebuilt.$$"
    local entry rel dest i
    local -a srcs=() dests=() backups=() had=()

    rm -rf -- "$work"
    mkdir -p -- "$home/.local" "$home/.config" || return 1
    if ! cp -R -- "$stage/." "$work"; then
        rm -rf -- "$work"
        return 1
    fi
    [[ -d "$work/bin" && -f "$work/lib/caelestia/version" ]] || {
        rm -rf -- "$work"
        return 1
    }

    local -a bin_entries=()
    for entry in "$work"/bin/*; do
        [[ -e "$entry" || -L "$entry" ]] || continue
        bin_entries+=("$entry")
    done
    ((${#bin_entries[@]} > 0)) || {
        rm -rf -- "$work"
        return 1
    }
    for entry in "${bin_entries[@]}"; do
        srcs+=("$entry")
        dests+=("$home/.local/bin/${entry##*/}")
    done
    for rel in lib/caelestia lib/qt6/qml/Caelestia lib/qt6/qml/M3Shapes quickshell/caelestia; do
        [[ -e "$work/$rel" || -L "$work/$rel" ]] || continue
        srcs+=("$work/$rel")
        dests+=("$(_prebuilt_destination "$home" "$rel")")
    done

    for i in "${!srcs[@]}"; do
        dest="${dests[i]}"
        backups[i]="${dest%/*}/.caelestia-backup.$$.$i"
        had[i]=0
        if ! mkdir -p -- "${dest%/*}"; then
            _prebuilt_rollback_install "$i" dests backups had
            rm -rf -- "$work"
            return 1
        fi
        rm -rf -- "${backups[i]}"
        if [[ -e "$dest" || -L "$dest" ]]; then
            if ! mv -- "$dest" "${backups[i]}"; then
                _prebuilt_rollback_install "$i" dests backups had
                rm -rf -- "$work"
                return 1
            fi
            had[i]=1
        fi
        if ! mv -- "${srcs[i]}" "$dest"; then
            _prebuilt_rollback_install "$((i + 1))" dests backups had
            rm -rf -- "$work"
            return 1
        fi
    done

    for i in "${!backups[@]}"; do
        rm -rf -- "${backups[i]}"
    done
    rm -rf -- "$work"
    return 0
}

fi
