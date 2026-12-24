#!/usr/bin/env bash
if [[ -z "${CAELESTIA_SHELL_PROCESS_SOURCED:-}" ]]; then
CAELESTIA_SHELL_PROCESS_SOURCED=1

shell_process_is_quickshell() {
    local argv0="${1:-}" base
    base="${argv0##*/}"
    [[ "$base" == quickshell || "$base" == qs || "$base" == quickshell.* || "$base" == qs-* ]]
}

# Reads the NUL-separated argv of a process into SHELL_PROCESS_ARGV. Returns 1 when the
# process is gone or has no cmdline. Split from the matcher so the argv parsing can be
# tested without a /proc tree.
shell_process_read_pid_argv() {
    local pid="$1" proc="${CAELESTIA_PROC_ROOT:-/proc}"
    local -a raw=()
    SHELL_PROCESS_ARGV=()
    mapfile -d '' -t raw < "$proc/$pid/cmdline" 2>/dev/null || return 1
    ((${#raw[@]} > 0)) || return 1
    [[ "${raw[-1]}" != "" ]] || unset 'raw[${#raw[@]}-1]'
    SHELL_PROCESS_ARGV=("${raw[@]}")
}

# Accepts exactly the command line shape both launches use: quickshell <options>
# -p <config>. A config path is compared as one argument, never as a regex.
shell_process_argv_matches_config() {
    local config="$1" pid="${2:-0}" arg option="" i=0 found=0
    shift 2
    local -a argv
    if [[ "$pid" != 0 ]]; then
        shell_process_read_pid_argv "$pid" || return 1
        argv=("${SHELL_PROCESS_ARGV[@]}")
    else
        argv=("$@")
    fi
    ((${#argv[@]} > 0)) || return 1
    shell_process_is_quickshell "${argv[0]}" || return 1
    for ((i = 1; i < ${#argv[@]}; i++)); do
        arg="${argv[i]}"
        if [[ "$option" == "-p" || "$option" == "--path" ]]; then
            [[ "$arg" == "$config" ]] && found=1
            option=""
        elif [[ "$arg" == "-p" || "$arg" == "--path" ]]; then
            option="$arg"
        elif [[ "$arg" == -p?* ]]; then
            [[ "${arg#-p}" == "$config" ]] && found=1
        elif [[ "$arg" == --path=* ]]; then
            [[ "${arg#--path=}" == "$config" ]] && found=1
        fi
    done
    ((found == 1))
}

shell_process_matches_config() {
    local pid="$1" config="$2"
    [[ "$pid" != "$$" ]] || return 1
    shell_process_argv_matches_config "$config" "$pid"
}

shell_process_pids() {
    local config="$1" proc="${CAELESTIA_PROC_ROOT:-/proc}" pid
    [[ -n "$config" ]] || return 1
    for pid in "$proc"/[0-9]*; do
        [[ -d "$pid" ]] || continue
        [[ -O "$pid" ]] || continue
        pid="${pid##*/}"
        shell_process_matches_config "$pid" "$config" && printf '%s\n' "$pid"
    done
}

shell_process_running() {
    local config="$1"
    [[ -n "$config" ]] || return 1
    [[ -n "$(shell_process_pids "$config")" ]]
}

# Stops every matching process for one config. Kept separate so `stop_all` can iterate the
# candidates without each caller owning the loop.
shell_process_stop_one() {
    local config="$1" signal="${2:-TERM}" pids pid
    [[ -n "$config" ]] || return 0
    pids="$(shell_process_pids "$config")" || return 1
    while IFS= read -r pid; do
        [[ -n "$pid" ]] || continue
        kill "-$signal" "$pid" 2>/dev/null || true
    done <<< "$pids"
}

shell_process_config_candidates() {
    local candidate
    [[ -n "${CAELESTIA_SHELL_CONFIG:-}" ]] && printf '%s\n' "$CAELESTIA_SHELL_CONFIG"
    for candidate in /etc/xdg/quickshell/caelestia/shell.qml \
        "$HOME/.config/quickshell/caelestia/shell.qml"; do
        [[ -f "$candidate" ]] && printf '%s\n' "$candidate"
    done
}

# These two are the canonical entry points: they own the candidate enumeration so no caller
# repeats the `while read ... < <(shell_process_config_candidates)` loop.
shell_process_running_any() {
    local config
    while IFS= read -r config; do
        [[ -n "$config" ]] || continue
        shell_process_running "$config" && return 0
    done < <(shell_process_config_candidates)
    return 1
}

shell_process_stop_all() {
    local signal="${1:-TERM}" config
    while IFS= read -r config; do
        [[ -n "$config" ]] || continue
        shell_process_stop_one "$config" "$signal" || true
    done < <(shell_process_config_candidates)
}
fi
