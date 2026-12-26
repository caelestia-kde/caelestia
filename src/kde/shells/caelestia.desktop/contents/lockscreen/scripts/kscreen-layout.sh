#!/bin/sh

command -v kscreen-doctor >/dev/null 2>&1 || exit 0

unix_sockets_file="${CAELESTIA_PROC_NET_UNIX:-/proc/net/unix}"
x11_socket_dir="${CAELESTIA_X11_SOCKET_DIR:-/tmp/.X11-unix}"

runtime_dir="${XDG_RUNTIME_DIR:-}"
if [ -z "$runtime_dir" ]; then
    uid="$(id -u 2>/dev/null || true)"
    if [ -n "$uid" ] && [ -d "/run/user/$uid" ]; then
        runtime_dir="/run/user/$uid"
    fi
fi

is_live_unix_socket() {
    if [ -z "$1" ] || [ ! -S "$1" ] || [ ! -w "$1" ]; then
        return 1
    fi
    [ -r "$unix_sockets_file" ] || return 0

    resolved_sock="$1"
    if command -v readlink >/dev/null 2>&1; then
        canon_sock="$(readlink -f "$1" 2>/dev/null || true)"
        if [ -n "$canon_sock" ]; then
            resolved_sock="$canon_sock"
        fi
    fi

    awk -v raw="$1" -v canon="$resolved_sock" '
        NR > 1 && $4 != "00000000" && NF >= 8 {
            path = $0
            sub(/^[[:space:]]*([^[:space:]]+[[:space:]]+){7}/, "", path)
            if (path == raw || path == canon) {
                found = 1
                exit
            }
        }
        END { exit(found ? 0 : 1) }
    ' "$unix_sockets_file" 2>/dev/null
}

is_live_wayland_display() {
    case "$1" in
        "") return 1 ;;
        /*) is_live_unix_socket "$1" ;;
        *)
            [ -n "$runtime_dir" ] || return 1
            is_live_unix_socket "${runtime_dir}/$1"
            ;;
    esac
}

is_live_x11_display() {
    case "$1" in
        "") return 1 ;;
        :*|unix:*)
            x_num="${1#unix}"
            x_num="${x_num#:}"
            x_num="${x_num%%.*}"
            case "$x_num" in
                ""|*[!0-9]*) return 1 ;;
                *) ;;
            esac
            is_live_unix_socket "${x11_socket_dir}/X${x_num}"
            ;;
        *)
            return 1
            ;;
    esac
}

wayland_display=""
if is_live_wayland_display "${WAYLAND_DISPLAY:-}"; then
    wayland_display="$WAYLAND_DISPLAY"
fi

systemd_wayland=""
systemd_x11=""
systemd_xauth=""
systemd_session_type=""
if [ -z "$wayland_display" ] && command -v systemctl >/dev/null 2>&1; then
    systemd_env="$(systemctl --user show-environment 2>/dev/null || true)"
    if [ -n "$systemd_env" ]; then
        while IFS= read -r line; do
            case "$line" in
                WAYLAND_DISPLAY=*) systemd_wayland="${line#WAYLAND_DISPLAY=}" ;;
                DISPLAY=*) systemd_x11="${line#DISPLAY=}" ;;
                XAUTHORITY=*) systemd_xauth="${line#XAUTHORITY=}" ;;
                XDG_SESSION_TYPE=*) systemd_session_type="${line#XDG_SESSION_TYPE=}" ;;
                *) ;;
            esac
        done <<EOF
$systemd_env
EOF
    fi
    if is_live_wayland_display "$systemd_wayland"; then
        wayland_display="$systemd_wayland"
    fi
fi

if [ -z "$wayland_display" ] && [ -n "$runtime_dir" ] && [ -d "$runtime_dir" ]; then
    for candidate in "$runtime_dir"/wayland-*; do
        case "$candidate" in
            *.lock) continue ;;
            *) ;;
        esac
        if is_live_unix_socket "$candidate"; then
            wayland_display="${candidate##*/}"
            break
        fi
    done
fi

if [ -n "$wayland_display" ]; then
    if [ -z "${XDG_RUNTIME_DIR:-}" ] && [ -n "$runtime_dir" ]; then
        export XDG_RUNTIME_DIR="$runtime_dir"
    fi
    export WAYLAND_DISPLAY="$wayland_display"
    export QT_QPA_PLATFORM="wayland;offscreen"
    exec kscreen-doctor -j 2>/dev/null
fi

session_type="${XDG_SESSION_TYPE:-$systemd_session_type}"
case "$session_type" in
    [Ww][Aa][Yy][Ll][Aa][Nn][Dd]) exit 0 ;;
    "")
        case "${QT_QPA_PLATFORM:-}" in
            wayland|wayland-*) exit 0 ;;
            *) ;;
        esac
        ;;
    *) ;;
esac

x11_display=""
if is_live_x11_display "${DISPLAY:-}"; then
    x11_display="$DISPLAY"
elif [ -n "$systemd_x11" ] && is_live_x11_display "$systemd_x11"; then
    x11_display="$systemd_x11"
fi

if [ -n "$x11_display" ]; then
    unset WAYLAND_DISPLAY
    export DISPLAY="$x11_display"
    if [ -z "${XAUTHORITY:-}" ] && [ -n "$systemd_xauth" ] && [ -r "$systemd_xauth" ]; then
        export XAUTHORITY="$systemd_xauth"
    fi
    export QT_QPA_PLATFORM="xcb;offscreen"
    exec kscreen-doctor -j 2>/dev/null
fi

exit 0
