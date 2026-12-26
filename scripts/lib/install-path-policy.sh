#!/usr/bin/env bash
# Path policy for the privileged install copy. It is sourced by the host side of
# install-fs.sh and copied verbatim into the root-side script, so there is one definition
# of what counts as a sensitive path and what an allowlist entry may match.
if [[ -z "${CAELESTIA_INSTALL_PATH_POLICY_SOURCED:-}" ]]; then
CAELESTIA_INSTALL_PATH_POLICY_SOURCED=1

path_has_no_traversal() {
    case "$1" in
        ""|.|..|./*|../*|*/.|*/..|*/./*|*/../*|*//*|/*) return 1 ;;
    esac
    return 0
}

path_is_sensitive() {
    local rel="$1" normalized

    path_has_no_traversal "$rel" || return 0
    normalized="${rel#./}"
    case "$normalized" in
        bin/*|sbin/*|lib/*|lib64/*) normalized="usr/$normalized" ;;
    esac
    case "/$normalized/" in
        */systemd/*|*/udev/*|*/polkit-1/*|*/autostart/*|*/security/*) return 0 ;;
        */pam.d/*|*/sudoers/*|*/sudoers.d/*|*/tmpfiles.d/*|*/sysctl.d/*|*/binfmt.d/*|*/modprobe.d/*) return 0 ;;
        */modules-load.d/*|*/ld.so.conf.d/*|*/profile.d/*|*/init.d/*|*/cron*/) return 0 ;;
        */dbus-1/system.d/*|*/dbus-1/system-services/*) return 0 ;;
    esac
    case "$normalized" in
        etc/passwd|etc/shadow|etc/group|etc/gshadow|etc/sudoers|etc/ld.so.preload|etc/profile|etc/bash.bashrc|etc/environment) return 0 ;;
        usr/bin/sudo|usr/bin/su|usr/bin/dd|usr/bin/chmod|usr/bin/chown|usr/bin/install|usr/bin/cp|usr/bin/mv|usr/bin/rm|usr/bin/ln|usr/bin/bash|usr/bin/sh|usr/bin/env|usr/bin/systemctl|usr/bin/pkexec) return 0 ;;
        usr/local/bin/sudo|usr/local/bin/su|usr/local/bin/dd|usr/local/bin/chmod|usr/local/bin/chown|usr/local/bin/install|usr/local/bin/cp|usr/local/bin/mv|usr/local/bin/rm|usr/local/bin/ln|usr/local/bin/bash|usr/local/bin/sh|usr/local/bin/env|usr/local/bin/systemctl|usr/local/bin/pkexec) return 0 ;;
    esac
    return 1
}

path_matches_allowlist() {
    local rel="$1" existing="${2:-0}" pattern matched=0
    shift 2

    path_has_no_traversal "$rel" || return 1
    path_is_sensitive "$rel" && return 1
    if [[ "$existing" -eq 1 ]]; then
        case "/$rel/" in
            */bin/*|*/sbin/*) return 1 ;;
        esac
    fi
    for pattern in "$@"; do
        path_has_no_traversal "${pattern%/}" || return 1
        case "$pattern" in
            */) [[ "$rel" == "$pattern"* ]] && matched=1 ;;
            *) [[ "$rel" == "$pattern" ]] && matched=1 ;;
        esac
    done
    [[ "$matched" -eq 1 ]]
}

fi
