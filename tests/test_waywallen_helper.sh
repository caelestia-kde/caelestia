#!/usr/bin/env bash
# suite: fast

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$REPO_ROOT/tests/helpers.sh"
source "$REPO_ROOT/scripts/lib/log.sh"
source "$REPO_ROOT/scripts/lib/privileges.sh"
source "$REPO_ROOT/scripts/lib/packages.sh"
source "$REPO_ROOT/scripts/lib/waywallen.sh"

stub_qdbus6() {
    local dir="$1" status="${2:-0}"
    mkdir -p "$dir"
    cat > "$dir/qdbus6" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "\$QDBUS_LOG"
if [[ "\$*" == *"PlasmaShell.shell"* ]]; then
    printf 'caelestia.desktop\n'
    exit 0
fi
if [[ "\$*" == *"evaluateScript"* ]]; then
    exit $status
fi
exit 1
EOF
    chmod +x "$dir/qdbus6"
}

stub_systemctl() {
    local dir="$1"
    mkdir -p "$dir"
    cat > "$dir/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$SYSTEMCTL_LOG"
exit 0
EOF
    chmod +x "$dir/systemctl"
}

fake_waywallen_packages() {
    local tmp="$1"
    mkdir -p "$tmp/packages" "$tmp/bin"
    : > "$tmp/packages/waywallen"
    : > "$tmp/packages/plasma-wallpaper-waywallen"
    printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/waywallen"
    chmod +x "$tmp/bin/waywallen"
}

test_ensure_waywallen_skips_non_arch() {
    local rc=0
    (
        BASE_DISTRO=debian
        ensure_waywallen
    ) || rc=$?
    assert_eq 2 "$rc" "ensure_waywallen should return 2 on non-Arch distros"
}

test_ensure_waywallen_installs_and_configures() {
    local tmp
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home/.config/caelestia" "$tmp/packages" "$tmp/bin"
    cat > "$tmp/home/.config/caelestia/shell.json" <<'JSON'
{
    "appearance": {
        "blur": true
    },
    "background": {
        "wallpaperEngine": "auto",
        "spanScreens": true
    }
}
JSON
    stub_qdbus6 "$tmp/bin" 0
    stub_systemctl "$tmp/bin"
    cat > "$tmp/home/.config/plasma-caelestia.desktop-appletsrc" <<'CONF'
[Containments][1]
formfactor=0
plugin=org.kde.plasma.folder
wallpaperplugin=org.kde.image

[Containments][2]
formfactor=2
plugin=org.kde.panel
CONF

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        QDBUS_LOG="$tmp/qdbus.log"
        SYSTEMCTL_LOG="$tmp/systemctl.log"
        export QDBUS_LOG SYSTEMCTL_LOG
        BASE_DISTRO=arch
        package_present() {
            case "$1" in
                waywallen|plasma-wallpaper-waywallen|open-wallpaper-engine)
                    [[ -f "$tmp/packages/$1" ]]
                    ;;
                *) return 1 ;;
            esac
        }
        waywallen_binary_present() {
            package_present waywallen && [[ -x "$tmp/bin/waywallen" ]]
        }
        waywallen_plasma_plugin_present() { package_present plasma-wallpaper-waywallen; }
        waywallen_owe_plugin_present() { package_present open-wallpaper-engine; }
        yay() {
            printf '%s\n' "$*" >> "$tmp/yay.log"
            local arg
            for arg in "$@"; do
                case "$arg" in
                    waywallen|plasma-wallpaper-waywallen|open-wallpaper-engine)
                        : > "$tmp/packages/$arg"
                        ;;
                esac
            done
            if [[ " $* " == *" waywallen "* ]]; then
                printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/waywallen"
                chmod +x "$tmp/bin/waywallen"
            fi
        }
        if ! ensure_waywallen; then
            exit 1
        fi
    ) || fail "ensure_waywallen should install and configure Waywallen on Arch"

    python3 - "$tmp/home/.config/caelestia/shell.json" <<'PY' || fail "ensure_waywallen should configure Caelestia background settings"
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
assert data["appearance"]["blur"] is True, data
background = data["background"]
assert background["wallpaperEngine"] == "waywallen", background
assert background["wallpaperEnabled"] is False, background
assert background["disableQuickshellDesktop"] is False, background
assert background["spanScreens"] is True, background
PY

    local entry="$tmp/home/.config/autostart/org.waywallen.waywallen.desktop"
    assert_file_exists "$entry" "ensure_waywallen should enable Waywallen login autostart"
    local expected_entry
    expected_entry="[Desktop Entry]
Type=Application
Name=Waywallen
Exec=env \"$tmp/bin/waywallen\" --no-ui
TryExec=$tmp/bin/waywallen
Icon=org.waywallen.waywallen
Terminal=false
X-Waywallen-Autostart=true"
    assert_eq "$expected_entry" "$(cat "$entry")" \
        "autostart entry should point to the installed executable"

    local expected_yay
    expected_yay="-S --needed --noconfirm waywallen plasma-wallpaper-waywallen
-S --needed --noconfirm open-wallpaper-engine"
    assert_eq "$expected_yay" "$(cat "$tmp/yay.log")" \
        "ensure_waywallen should install core packages first and Wallpaper Engine support separately"

    python3 - "$tmp/qdbus.log" <<'PY' || fail "ensure_waywallen should configure the live Plasma wallpaper plugin"
import sys

lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
assert any("evaluateScript" in line and "org.waywallen.kde" in line for line in lines), lines
PY

    python3 - "$tmp/systemctl.log" <<'PY' || fail "ensure_waywallen should disable the conflicting skwd-walld service"
import sys

lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
assert "--user disable --now skwd-walld.service" in lines, lines
PY

    python3 - "$tmp/home/.config/plasma-caelestia.desktop-appletsrc" <<'PY' || fail "ensure_waywallen should persist org.waywallen.kde even when the live apply succeeds"
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
sections = {}
for part in re.split(r"(?m)(?=^\[)", text):
    lines = part.splitlines()
    if not lines:
        continue
    sections[lines[0]] = "\n".join(lines[1:])
assert "wallpaperplugin=org.waywallen.kde" in sections["[Containments][1]"], sections["[Containments][1]"]
assert "wallpaperplugin=" not in sections["[Containments][2]"], sections["[Containments][2]"]
PY
}

test_ensure_waywallen_edits_appletsrc_without_plasma() {
    local tmp
    tmp="$(new_tmpdir)"
    fake_waywallen_packages "$tmp"
    : > "$tmp/packages/open-wallpaper-engine"
    mkdir -p "$tmp/home/.config"
    cat > "$tmp/home/.config/plasma-caelestia.desktop-appletsrc" <<'CONF'
[Containments][1]
formfactor=0
lastScreen=0
plugin=org.kde.plasma.folder
wallpaperplugin=org.kde.image

[Containments][1][Wallpaper][org.kde.image][General]
Image=file:///tmp/one.png

[Containments][2]
formfactor=0
lastScreen=1
plugin=org.kde.desktopcontainment

[Containments][3]
formfactor=2
plugin=org.kde.panel
CONF
    stub_qdbus6 "$tmp/bin" 1
    stub_systemctl "$tmp/bin"

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        QDBUS_LOG="$tmp/qdbus.log"
        SYSTEMCTL_LOG="$tmp/systemctl.log"
        export QDBUS_LOG SYSTEMCTL_LOG
        BASE_DISTRO=arch
        package_present() {
            case "$1" in
                waywallen|plasma-wallpaper-waywallen|open-wallpaper-engine)
                    [[ -f "$tmp/packages/$1" ]]
                    ;;
                *) return 1 ;;
            esac
        }
        waywallen_binary_present() { package_present waywallen; }
        waywallen_plasma_plugin_present() { package_present plasma-wallpaper-waywallen; }
        waywallen_owe_plugin_present() { package_present open-wallpaper-engine; }
        yay() {
            printf 'yay must not run when Waywallen is already installed\n' >&2
            return 1
        }
        if ! ensure_waywallen; then
            exit 1
        fi
    ) || fail "ensure_waywallen should succeed using live apply or appletsrc fallback"

    python3 - "$tmp/home/.config/plasma-caelestia.desktop-appletsrc" <<'PY' || fail "ensure_waywallen should persist org.waywallen.kde in desktop containments only"
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
sections = {}
for part in re.split(r"(?m)(?=^\[)", text):
    lines = part.splitlines()
    if not lines:
        continue
    sections[lines[0]] = "\n".join(lines[1:])
assert "wallpaperplugin=org.waywallen.kde" in sections["[Containments][1]"], sections["[Containments][1]"]
assert "wallpaperplugin=org.waywallen.kde" in sections["[Containments][2]"], sections["[Containments][2]"]
assert "wallpaperplugin=" not in sections["[Containments][3]"], sections["[Containments][3]"]
assert "[Containments][1][Wallpaper][org.kde.image][General]" in sections, sections.keys()
PY
}

test_ensure_waywallen_reuses_existing_install() {
    local tmp
    tmp="$(new_tmpdir)"
    fake_waywallen_packages "$tmp"
    : > "$tmp/packages/open-wallpaper-engine"
    mkdir -p "$tmp/home/.config/autostart"
    printf 'user-custom-autostart\n' > "$tmp/home/.config/autostart/org.waywallen.waywallen.desktop"
    stub_qdbus6 "$tmp/bin" 0
    stub_systemctl "$tmp/bin"

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        QDBUS_LOG="$tmp/qdbus.log"
        SYSTEMCTL_LOG="$tmp/systemctl.log"
        export QDBUS_LOG SYSTEMCTL_LOG
        BASE_DISTRO=arch
        package_present() {
            case "$1" in
                waywallen|plasma-wallpaper-waywallen|open-wallpaper-engine) return 0 ;;
                *) return 1 ;;
            esac
        }
        waywallen_binary_present() { package_present waywallen; }
        waywallen_plasma_plugin_present() { package_present plasma-wallpaper-waywallen; }
        waywallen_owe_plugin_present() { package_present open-wallpaper-engine; }
        yay() {
            printf 'yay must not run when Waywallen is already installed\n' >&2
            return 1
        }
        if ! ensure_waywallen; then
            exit 1
        fi
    ) || fail "ensure_waywallen should succeed when Waywallen is already installed"

    assert_eq "user-custom-autostart" \
        "$(cat "$tmp/home/.config/autostart/org.waywallen.waywallen.desktop")" \
        "ensure_waywallen must not overwrite an existing autostart entry"
    python3 - "$tmp/home/.config/caelestia/shell.json" <<'PY' || fail "ensure_waywallen should create shell.json when absent"
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
assert data["background"]["wallpaperEngine"] == "waywallen", data
PY
}

test_ensure_waywallen_adds_missing_wallpaper_engine_support() {
    local tmp
    tmp="$(new_tmpdir)"
    fake_waywallen_packages "$tmp"
    stub_qdbus6 "$tmp/bin" 0
    stub_systemctl "$tmp/bin"

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        QDBUS_LOG="$tmp/qdbus.log"
        SYSTEMCTL_LOG="$tmp/systemctl.log"
        export QDBUS_LOG SYSTEMCTL_LOG
        BASE_DISTRO=arch
        package_present() {
            case "$1" in
                waywallen|plasma-wallpaper-waywallen|open-wallpaper-engine)
                    [[ -f "$tmp/packages/$1" ]]
                    ;;
                *) return 1 ;;
            esac
        }
        waywallen_binary_present() { package_present waywallen; }
        waywallen_plasma_plugin_present() { package_present plasma-wallpaper-waywallen; }
        waywallen_owe_plugin_present() { package_present open-wallpaper-engine; }
        yay() {
            printf '%s\n' "$*" >> "$tmp/yay.log"
            : > "$tmp/packages/open-wallpaper-engine"
        }
        if ! ensure_waywallen; then
            exit 1
        fi
    ) || fail "ensure_waywallen should add Wallpaper Engine support to an existing install"

    assert_eq "-S --needed --noconfirm open-wallpaper-engine" "$(cat "$tmp/yay.log")" \
        "ensure_waywallen should only install the missing open-wallpaper-engine package"
    assert_file_exists "$tmp/packages/open-wallpaper-engine" \
        "open-wallpaper-engine should be installed when missing"
}

test_ensure_waywallen_reports_failure_without_aur_helper() {
    local tmp
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home" "$tmp/bin"

    local rc=0
    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin"
        BASE_DISTRO=arch
        package_present() { return 1; }
        waywallen_binary_present() { return 1; }
        waywallen_plasma_plugin_present() { return 1; }
        waywallen_owe_plugin_present() { return 1; }
        ensure_waywallen
    ) || rc=$?
    assert_eq 1 "$rc" "ensure_waywallen should fail when Waywallen is missing and no AUR helper exists"
}

stub_gdbus() {
    local dir="$1"
    mkdir -p "$dir"
    cat > "$dir/gdbus" <<'EOF'
#!/usr/bin/env bash
printf '(<uint16 %s>,)\n' "$FAKE_WS_PORT"
EOF
    chmod +x "$dir/gdbus"
}

start_fake_waywallen_ws() {
    local tmp="$1" existing_lib="${2:-}"
    cat > "$tmp/fake_ws.py" <<'PY'
import os
import socket
import struct
import sys

port_file, log_file = sys.argv[1], sys.argv[2]
initial = sys.argv[3] if len(sys.argv) > 3 else ""
libs = [initial] if initial else []


def read_varint(data, i):
    shift = value = 0
    while True:
        b = data[i]
        i += 1
        value |= (b & 0x7F) << shift
        if not b & 0x80:
            return value, i
        shift += 7


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def fv(num, val):
    return varint(num << 3) + varint(val)


def fb(num, data):
    if isinstance(data, str):
        data = data.encode()
    return varint((num << 3) | 2) + varint(len(data)) + data


def parse(data):
    i = 0
    out = []
    while i < len(data):
        key, i = read_varint(data, i)
        num, wire = key >> 3, key & 7
        if wire == 0:
            val, i = read_varint(data, i)
        elif wire == 2:
            ln, i = read_varint(data, i)
            val = data[i:i + ln]
            i += ln
        elif wire == 1:
            val = data[i:i + 8]
            i += 8
        elif wire == 5:
            val = data[i:i + 4]
            i += 4
        else:
            raise ValueError(wire)
        out.append((num, wire, val))
    return out


def find(fields, num, default=None):
    for n, _, val in fields:
        if n == num:
            return val
    return default


def send_frame(conn, payload):
    ln = len(payload)
    if ln < 126:
        head = bytes([0x82, ln])
    elif ln < 65536:
        head = bytes([0x82, 126]) + struct.pack("!H", ln)
    else:
        head = bytes([0x82, 127]) + struct.pack("!Q", ln)
    conn.sendall(head + payload)


def handle(conn):
    buf = b""
    while b"\r\n\r\n" not in buf:
        chunk = conn.recv(4096)
        if not chunk:
            return
        buf += chunk
    buf = buf.split(b"\r\n\r\n", 1)[1]
    conn.sendall(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
    while True:
        while len(buf) < 2:
            chunk = conn.recv(4096)
            if not chunk:
                return
            buf += chunk
        b1, b2 = buf[0], buf[1]
        idx = 2
        ln = b2 & 0x7F
        if ln == 126:
            while len(buf) < idx + 2:
                chunk = conn.recv(4096)
                if not chunk:
                    return
                buf += chunk
            ln = struct.unpack("!H", buf[idx:idx + 2])[0]
            idx += 2
        elif ln == 127:
            while len(buf) < idx + 8:
                chunk = conn.recv(4096)
                if not chunk:
                    return
                buf += chunk
            ln = struct.unpack("!Q", buf[idx:idx + 8])[0]
            idx += 8
        masked = bool(b2 & 0x80)
        mask = None
        if masked:
            while len(buf) < idx + 4:
                chunk = conn.recv(4096)
                if not chunk:
                    return
                buf += chunk
            mask = buf[idx:idx + 4]
            idx += 4
        while len(buf) < idx + ln:
            chunk = conn.recv(4096)
            if not chunk:
                return
            buf += chunk
        payload = buf[idx:idx + ln]
        buf = buf[idx + ln:]
        if not masked:
            continue
        payload = bytes(c ^ mask[i % 4] for i, c in enumerate(payload))
        fields = parse(payload)
        rid = find(fields, 1, 0)
        add_req = find(fields, 27)
        if add_req is not None:
            req_fields = parse(add_req)
            path = find(req_fields, 1, b"").decode()
            plugin = find(req_fields, 2, b"").decode()
            with open(log_file, "a", encoding="utf-8") as handle_log:
                handle_log.write(f"add\t{plugin}\t{path}\n")
            libs.append(path)
            response = fv(1, rid) + fv(2, 1) + fb(27, b"")
        else:
            entries = b"".join(
                fb(
                    1,
                    fv(1, index + 1)
                    + fb(2, path)
                    + fb(3, "wallpaper_engine")
                    + fb(4, "Steam"),
                )
                for index, path in enumerate(libs)
            )
            send_frame(conn, fb(2, b""))
            response = fv(1, rid) + fv(2, 1) + fb(26, entries)
        send_frame(conn, fb(1, response))


def main():
    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("127.0.0.1", 0))
    srv.listen(5)
    port = srv.getsockname()[1]
    tmp = port_file + ".tmp"
    with open(tmp, "w", encoding="utf-8") as handle_port:
        handle_port.write(str(port))
    os.replace(tmp, port_file)
    while True:
        conn, _ = srv.accept()
        try:
            handle(conn)
        finally:
            conn.close()


main()
PY
    rm -f "$tmp/ws-port" "$tmp/ws-requests.log"
    python3 "$tmp/fake_ws.py" "$tmp/ws-port" "$tmp/ws-requests.log" "$existing_lib" &
    FAKE_WS_PID=$!
    local _
    for _ in {1..100}; do
        [[ -s "$tmp/ws-port" ]] && return 0
        sleep 0.05
    done
    fail "fake Waywallen websocket server did not start"
    return 1
}

stop_fake_waywallen_ws() {
    if [[ -n "${FAKE_WS_PID:-}" ]]; then
        kill "$FAKE_WS_PID" 2>/dev/null || true
        wait "$FAKE_WS_PID" 2>/dev/null || true
        FAKE_WS_PID=""
    fi
}

test_configure_waywallen_steam_libraries_adds_local_and_flatpak_defaults() {
    local tmp
    tmp="$(new_tmpdir)"
    local local_root="$tmp/home/.local/share/Steam"
    local flatpak_root="$tmp/home/.var/app/com.valvesoftware.Steam/data/Steam"
    mkdir -p \
        "$local_root/steamapps/workshop/content/431960" \
        "$flatpak_root/steamapps/workshop/content/431960" \
        "$tmp/home/.steam"
    ln -s ../.local/share/Steam "$tmp/home/.steam/steam"
    stub_gdbus "$tmp/bin"
    start_fake_waywallen_ws "$tmp" "$local_root/steamapps" || return 0

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        FAKE_WS_PORT="$(cat "$tmp/ws-port")"
        export FAKE_WS_PORT
        waywallen_owe_plugin_present() { return 0; }
        configure_waywallen_steam_libraries || exit 1
        configure_waywallen_steam_libraries || exit 1
    ) || fail "configure_waywallen_steam_libraries should configure the default Steam libraries"

    stop_fake_waywallen_ws
    local expected
    expected="$(printf 'add\twallpaper_engine\t%s' "$flatpak_root/steamapps")"
    assert_eq "$expected" "$(cat "$tmp/ws-requests.log")" \
        "should add the Flatpak steamapps root once and skip the existing local steamapps library"
}

test_configure_waywallen_steam_libraries_uses_steamapps_not_steam_root() {
    local tmp
    tmp="$(new_tmpdir)"
    local local_root="$tmp/home/.local/share/Steam"
    mkdir -p "$local_root/steamapps/workshop/content/431960"
    stub_gdbus "$tmp/bin"
    start_fake_waywallen_ws "$tmp" "$local_root" || return 0

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        FAKE_WS_PORT="$(cat "$tmp/ws-port")"
        export FAKE_WS_PORT
        waywallen_owe_plugin_present() { return 0; }
        configure_waywallen_steam_libraries || exit 1
    ) || fail "configure_waywallen_steam_libraries should register steamapps even when only the Steam root is registered"

    stop_fake_waywallen_ws
    local expected
    expected="$(printf 'add\twallpaper_engine\t%s' "$local_root/steamapps")"
    assert_eq "$expected" "$(cat "$tmp/ws-requests.log")" \
        "a library pointing at the Steam root must not replace the required steamapps path"
}

test_configure_waywallen_steam_libraries_starts_daemon() {
    local tmp
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home/.local/share/Steam/steamapps" "$tmp/bin"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp/bin/gdbus"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$tmp/bin/qdbus6"
    chmod +x "$tmp/bin/gdbus" "$tmp/bin/qdbus6"
    cat > "$tmp/bin/waywallen" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$tmp/waywallen.log"
exit 0
EOF
    chmod +x "$tmp/bin/waywallen"

    local rc=0
    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        WAYWALLEN_BIN="$tmp/bin/waywallen"
        WAYWALLEN_WS_WAIT_ATTEMPTS=1
        waywallen_owe_plugin_present() { return 0; }
        configure_waywallen_steam_libraries
    ) || rc=$?
    assert_eq 1 "$rc" "configure_waywallen_steam_libraries should fail when the daemon stays unreachable"
    assert_eq "--no-ui --no-tray" "$(cat "$tmp/waywallen.log")" \
        "helper should launch the Waywallen daemon before configuring Steam libraries"
}

test_apply_waywallen_config_configures_steam_libraries() {
    local tmp
    tmp="$(new_tmpdir)"
    local local_root="$tmp/home/.local/share/Steam"
    mkdir -p "$local_root/steamapps"
    stub_gdbus "$tmp/bin"
    start_fake_waywallen_ws "$tmp" || return 0

    (
        HOME="$tmp/home"
        XDG_CONFIG_HOME="$tmp/home/.config"
        XDG_CACHE_HOME="$tmp/home/.cache"
        PATH="$tmp/bin:/usr/bin:/bin"
        FAKE_WS_PORT="$(cat "$tmp/ws-port")"
        export FAKE_WS_PORT
        waywallen_owe_plugin_present() { return 0; }
        apply_waywallen_shell_config() { return 0; }
        enable_waywallen_autostart() { return 0; }
        disable_skwd_walld() { return 0; }
        configure_waywallen_plasma() { return 0; }
        apply_waywallen_config || exit 1
    ) || fail "apply_waywallen_config should configure the default Steam libraries"

    stop_fake_waywallen_ws
    local expected
    expected="$(printf 'add\twallpaper_engine\t%s' "$local_root/steamapps")"
    assert_eq "$expected" "$(cat "$tmp/ws-requests.log")" \
        "apply_waywallen_config should register the local steamapps library"
}

run_tests
