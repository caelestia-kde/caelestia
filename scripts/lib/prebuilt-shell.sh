#!/usr/bin/env bash
if [[ -z "${CAELESTIA_PREBUILT_SHELL_SOURCED:-}" ]]; then
CAELESTIA_PREBUILT_SHELL_SOURCED=1

install_prebuilt_archive() {
    local archive="$1" listing="$2" home="$3" stage="${4:-}"
    shift 4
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

# The three trees the archive replaces: install bin, data lib and the shell config. Moving
# each old tree aside and rolling all of them back on any failure is the same transaction
# every time, so one helper drives the whole set instead of a rollback block per tree.
_prebuilt_move_aside() {
    local tree="$1" backup="$2" had_var="$3"
    [[ -e "$tree" || -L "$tree" ]] || return 0
    mv -- "$tree" "$backup" || return 1
    printf -v "$had_var" 1
}

_prebuilt_restore() {
    local home="$1" had_bin="$2" old_bin="$3" had_lib="$4" old_lib="$5" had_config="$6" old_config="$7"
    rm -rf -- "$home/.config/quickshell/caelestia" "$home/.local/bin" "$home/.local/lib"
    [[ "$had_bin" -eq 1 ]] && mv -- "$old_bin" "$home/.local/bin"
    [[ "$had_lib" -eq 1 ]] && mv -- "$old_lib" "$home/.local/lib"
    [[ "$had_config" -eq 1 ]] && mv -- "$old_config" "$home/.config/quickshell"
    return 0
}

install_prebuilt_archive_local() {
    local stage="$1" home="$2"
    local root="$home/.config/quickshell/caelestia"
    local home_stage="$home/.local/.caelestia-prebuilt.$$"
    local old_bin="$home/.local/.caelestia-bin.$$"
    local old_lib="$home/.local/.caelestia-lib.$$"
    local old_config="$home/.config/.caelestia-quickshell.$$"
    local had_bin=0 had_lib=0 had_config=0

    rm -rf -- "$home_stage" "$old_bin" "$old_lib" "$old_config"
    mkdir -p -- "$home/.local" "$home/.config" || return 1
    if ! cp -R -- "$stage/." "$home_stage"; then
        rm -rf -- "$home_stage"
        return 1
    fi
    [[ -d "$home_stage/bin" && -f "$home_stage/lib/caelestia/version" ]] || {
        rm -rf -- "$home_stage"
        return 1
    }

    if ! _prebuilt_move_aside "$home/.local/bin" "$old_bin" had_bin ||
        ! _prebuilt_move_aside "$home/.local/lib" "$old_lib" had_lib ||
        ! _prebuilt_move_aside "$home/.config/quickshell" "$old_config" had_config; then
        _prebuilt_restore "$home" "$had_bin" "$old_bin" "$had_lib" "$old_lib" "$had_config" "$old_config"
        rm -rf -- "$home_stage"
        return 1
    fi
    if ! mv -- "$home_stage/bin" "$home/.local/bin" ||
        ! mv -- "$home_stage/lib" "$home/.local/lib" ||
        ! mkdir -p -- "$home/.config/quickshell" ||
        ! mv -- "$home_stage/quickshell/caelestia" "$root"; then
        _prebuilt_restore "$home" "$had_bin" "$old_bin" "$had_lib" "$old_lib" "$had_config" "$old_config"
        rm -rf -- "$home_stage"
        return 1
    fi
    [[ "$had_bin" -eq 1 ]] && rm -rf -- "$old_bin"
    [[ "$had_lib" -eq 1 ]] && rm -rf -- "$old_lib"
    [[ "$had_config" -eq 1 ]] && rm -rf -- "$old_config"
    rm -rf -- "$home_stage"
    return 0
}

fi
