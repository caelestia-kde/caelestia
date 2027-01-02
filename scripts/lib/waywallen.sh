#!/usr/bin/env bash
if [[ -z "${CAELESTIA_WAYWALLEN_SOURCED:-}" ]]; then
CAELESTIA_WAYWALLEN_SOURCED=1

source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/log.sh" 2>/dev/null || true
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/privileges.sh" 2>/dev/null || true
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/packages.sh" 2>/dev/null || true

waywallen_binary_present() {
    command -v waywallen >/dev/null 2>&1 || \
    package_present "waywallen" 2>/dev/null
}

waywallen_plasma_plugin_present() {
    package_present "plasma-wallpaper-waywallen" 2>/dev/null || \
    [[ -d "${WAYWALLEN_PLASMA_DIR:-/usr/share/plasma/wallpapers}/org.waywallen.kde" ]] || \
    [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/plasma/wallpapers/org.waywallen.kde" ]]
}

waywallen_present() {
    waywallen_binary_present && waywallen_plasma_plugin_present
}

waywallen_owe_plugin_present() {
    package_present "open-wallpaper-engine" 2>/dev/null || \
    [[ -d "${WAYWALLEN_PLUGIN_DIR:-/usr/share/waywallen/plugins}/org.waywallen.open-wallpaper-engine" ]] || \
    [[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/waywallen/plugins/org.waywallen.open-wallpaper-engine" ]]
}

install_waywallen_arch() {
    local aur_helper=""
    if command -v yay >/dev/null 2>&1; then
        aur_helper="yay"
    elif command -v paru >/dev/null 2>&1; then
        aur_helper="paru"
    fi
    if [[ -z "$aur_helper" ]]; then
        warn "No AUR helper (yay or paru) found; cannot install Waywallen."
        return 1
    fi

    local -a missing=()
    local pkg
    for pkg in waywallen plasma-wallpaper-waywallen; do
        package_present "$pkg" || missing+=("$pkg")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        info "Installing Waywallen packages from the AUR: ${missing[*]}"
        "$aur_helper" -S --needed --noconfirm "${missing[@]}" || true
    fi

    for pkg in "${missing[@]}"; do
        if ! package_present "$pkg"; then
            warn "$pkg was not installed."
            record_failed_package "$pkg" 2>/dev/null || true
        fi
    done

    if ! waywallen_present; then
        return 1
    fi

    if ! waywallen_owe_plugin_present; then
        info "Installing Wallpaper Engine support (open-wallpaper-engine) from the AUR..."
        "$aur_helper" -S --needed --noconfirm open-wallpaper-engine || true
    fi
    if ! waywallen_owe_plugin_present; then
        warn "open-wallpaper-engine was not installed; Wallpaper Engine scenes will not be available."
        record_failed_package "open-wallpaper-engine" 2>/dev/null || true
    fi
    return 0
}

apply_waywallen_shell_config() {
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
    local shell_config="$config_dir/caelestia/shell.json"
    if ! command -v python3 >/dev/null 2>&1; then
        warn "python3 not found; cannot update $shell_config for Waywallen."
        return 1
    fi
    mkdir -p "$config_dir/caelestia"
    if ! python3 - "$shell_config" <<'PY'
import json
import os
import sys
from pathlib import Path

path = Path(sys.argv[1])
data = {}
if path.exists():
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        print(f"could not read {path}: {exc}", file=sys.stderr)
        sys.exit(1)
if not isinstance(data, dict):
    print(f"{path} does not contain a JSON object", file=sys.stderr)
    sys.exit(1)

background = data.get("background")
if not isinstance(background, dict):
    background = {}
    data["background"] = background
background["wallpaperEngine"] = "waywallen"
background["wallpaperEnabled"] = False
background["disableQuickshellDesktop"] = False

mode = path.stat().st_mode & 0o777 if path.exists() else 0o644
tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
try:
    tmp.write_text(json.dumps(data, indent=4) + "\n", encoding="utf-8")
    os.chmod(tmp, mode)
    tmp.replace(path)
except Exception:
    tmp.unlink(missing_ok=True)
    raise
PY
    then
        warn "Could not update $shell_config for Waywallen."
        return 1
    fi
    ok "Configured Caelestia to use Waywallen."
}

enable_waywallen_autostart() {
    local autostart_dir="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"
    local entry="$autostart_dir/org.waywallen.waywallen.desktop"
    local bin="${WAYWALLEN_BIN:-}"
    if [[ -z "$bin" ]]; then
        bin="$(command -v waywallen 2>/dev/null || true)"
    fi
    if [[ -z "$bin" || ! -x "$bin" ]]; then
        warn "Waywallen executable not found; skipping login autostart."
        return 1
    fi
    if [[ -e "$entry" ]]; then
        return 0
    fi
    mkdir -p "$autostart_dir"
    local tmp="$entry.tmp.$$"
    cat > "$tmp" <<EOF
[Desktop Entry]
Type=Application
Name=Waywallen
Exec=env "$bin" --no-ui
TryExec=$bin
Icon=org.waywallen.waywallen
Terminal=false
X-Waywallen-Autostart=true
EOF
    chmod 644 "$tmp"
    mv -f "$tmp" "$entry"
    ok "Enabled Waywallen at login."
}

configure_waywallen_plasma_file() {
    local file="$1"
    [[ -f "$file" ]] || return 1
    python3 - "$file" <<'PY'
import os
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
try:
    text = path.read_text(encoding="utf-8")
except OSError as exc:
    print(f"could not read {path}: {exc}", file=sys.stderr)
    sys.exit(1)

sections = re.split(r"(?m)(?=^\[)", text)
changed = False
desktop_sections = 0
result = []
for section in sections:
    lines = section.splitlines(keepends=True)
    if not lines:
        result.append(section)
        continue
    if not re.fullmatch(r"\[Containments\]\[\d+\]", lines[0].strip()):
        result.append(section)
        continue

    values = {}
    for line in lines[1:]:
        stripped = line.strip()
        if "=" in stripped:
            key, value = stripped.split("=", 1)
            values[key.lower()] = value.strip()
    formfactor = values.get("formfactor", "")
    plugin = values.get("plugin", "")
    is_desktop = (
        plugin in ("org.kde.desktopcontainment", "org.kde.plasma.folder")
        or formfactor == "0"
    )
    if not is_desktop or formfactor in ("2", "3") or plugin == "org.kde.panel":
        result.append(section)
        continue

    desktop_sections += 1
    rebuilt = [lines[0]]
    inserted = False
    for line in lines[1:]:
        stripped = line.strip()
        if stripped.lower().startswith("wallpaperplugin="):
            if not inserted:
                ending = "\n" if line.endswith("\n") else ""
                rebuilt.append(f"wallpaperplugin=org.waywallen.kde{ending}")
                inserted = True
                if stripped != "wallpaperplugin=org.waywallen.kde":
                    changed = True
            else:
                changed = True
            continue
        rebuilt.append(line)

    if not inserted:
        out = [lines[0]]
        added = False
        for line in lines[1:]:
            out.append(line)
            if not added and line.strip().startswith("plugin="):
                if not line.endswith("\n"):
                    out[-1] = line + "\n"
                out.append("wallpaperplugin=org.waywallen.kde\n")
                added = True
        if not added:
            if not out[0].endswith("\n"):
                out[0] += "\n"
            out.insert(1, "wallpaperplugin=org.waywallen.kde\n")
        rebuilt = out
        changed = True
    result.append("".join(rebuilt))

if desktop_sections == 0:
    sys.exit(1)

if changed:
    new_text = "".join(result)
    mode = path.stat().st_mode & 0o777
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        tmp.write_text(new_text, encoding="utf-8")
        os.chmod(tmp, mode)
        tmp.replace(path)
    except Exception:
        tmp.unlink(missing_ok=True)
        raise
PY
}

apply_waywallen_plasma_live() {
    command -v qdbus6 >/dev/null 2>&1 || return 1
    local script="var allDesktops = desktops(); for (var i = 0; i < allDesktops.length; i++) { allDesktops[i].wallpaperPlugin = 'org.waywallen.kde'; }"
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$script" >/dev/null 2>&1
}

configure_waywallen_plasma() {
    local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
    local live_applied=0
    if apply_waywallen_plasma_live; then
        live_applied=1
    fi

    local shell_pkg=""
    if command -v qdbus6 >/dev/null 2>&1; then
        shell_pkg="$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.shell 2>/dev/null || true)"
    fi

    local -a files=()
    local candidate existing=""
    if [[ -n "$shell_pkg" && -f "$config_dir/plasma-${shell_pkg}-appletsrc" ]]; then
        files+=("$config_dir/plasma-${shell_pkg}-appletsrc")
    fi
    for candidate in \
        "$config_dir/plasma-caelestia.desktop-appletsrc" \
        "$config_dir/plasma-org.kde.plasma.desktop-appletsrc"; do
        if [[ -f "$candidate" ]]; then
            for existing in "${files[@]}"; do
                [[ "$existing" == "$candidate" ]] && continue 2
            done
            files+=("$candidate")
        fi
    done

    local updated=0 file
    for file in "${files[@]}"; do
        if configure_waywallen_plasma_file "$file"; then
            updated=1
        fi
    done
    if [[ "$live_applied" -eq 1 || "$updated" -eq 1 ]]; then
        ok "Configured Plasma to use the Waywallen wallpaper plugin."
        return 0
    fi

    warn "Could not configure Plasma to use the Waywallen wallpaper plugin yet; Caelestia will apply it when the shell starts."
    return 1
}

disable_skwd_walld() {
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user disable --now skwd-walld.service >/dev/null 2>&1 || true
    fi
}

waywallen_ws_port() {
    if [[ -n "${WAYWALLEN_WS_PORT:-}" ]]; then
        printf '%s\n' "$WAYWALLEN_WS_PORT"
        return 0
    fi
    local out="" port=""
    if command -v gdbus >/dev/null 2>&1; then
        out="$(gdbus call --session \
            --dest org.waywallen.waywallen.Daemon \
            --object-path /org/waywallen/waywallen/Daemon \
            --method org.freedesktop.DBus.Properties.Get \
            org.waywallen.waywallen.Daemon1 WsPort 2>/dev/null || true)"
    fi
    if [[ -z "$out" ]] && command -v qdbus6 >/dev/null 2>&1; then
        out="$(qdbus6 org.waywallen.waywallen.Daemon \
            /org/waywallen/waywallen/Daemon \
            org.freedesktop.DBus.Properties.Get \
            org.waywallen.waywallen.Daemon1 WsPort 2>/dev/null || true)"
    fi
    port="$(printf '%s\n' "$out" | grep -oE '[0-9]+' | tail -n 1 || true)"
    if [[ -z "$port" || "$port" == "0" ]]; then
        return 1
    fi
    printf '%s\n' "$port"
}

ensure_waywallen_ws_port() {
    local port=""
    if port="$(waywallen_ws_port)"; then
        printf '%s\n' "$port"
        return 0
    fi
    local bin="${WAYWALLEN_BIN:-}"
    if [[ -z "$bin" ]]; then
        bin="$(command -v waywallen 2>/dev/null || true)"
    fi
    if [[ -z "$bin" || ! -x "$bin" ]]; then
        return 1
    fi
    if command -v setsid >/dev/null 2>&1; then
        setsid "$bin" --no-ui --no-tray </dev/null >/dev/null 2>&1 &
    else
        nohup "$bin" --no-ui --no-tray </dev/null >/dev/null 2>&1 &
    fi
    local attempts="${WAYWALLEN_WS_WAIT_ATTEMPTS:-40}"
    local i
    for ((i = 0; i < attempts; i++)); do
        sleep 0.2
        if port="$(waywallen_ws_port)"; then
            printf '%s\n' "$port"
            return 0
        fi
    done
    return 1
}

configure_waywallen_steam_libraries() {
    if ! waywallen_owe_plugin_present; then
        return 0
    fi
    local home="${HOME:-}"
    if [[ -z "$home" ]]; then
        return 1
    fi

    # Waywallen registers the `steamapps` directory itself (e.g.
    # `~/.local/share/Steam/steamapps`); that is where the Wallpaper Engine
    # plugin finds its Workshop content (`steamapps/workshop/content/431960`).
    local -a roots=()
    local candidate real seen=""
    for candidate in \
        "$home/.local/share/Steam/steamapps" \
        "$home/.var/app/com.valvesoftware.Steam/data/Steam/steamapps" \
        "$home/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps" \
        "$home/.steam/steam/steamapps"; do
        [[ -d "$candidate" ]] || continue
        real="$(readlink -f "$candidate" 2>/dev/null || printf '%s' "$candidate")"
        case "$seen" in
            *"|$real|"*) continue ;;
        esac
        seen="$seen|$real|"
        roots+=("$candidate")
    done
    if [[ ${#roots[@]} -eq 0 ]]; then
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        warn "python3 not found; cannot configure Waywallen Steam libraries."
        return 1
    fi

    local port=""
    if ! port="$(ensure_waywallen_ws_port)"; then
        warn "Could not reach the Waywallen daemon; add the Steam libraries in the Waywallen app."
        return 1
    fi

    local result="" line=""
    if ! result="$(python3 - "$port" "${roots[@]}" <<'PY'
import base64
import os
import socket
import struct
import sys
import time


class DaemonError(RuntimeError):
    def __init__(self, message, code):
        super().__init__(message)
        self.code = code


def read_varint(data, index):
    shift = 0
    value = 0
    while True:
        if index >= len(data):
            raise ValueError("truncated varint")
        byte = data[index]
        index += 1
        value |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return value, index
        shift += 7


def varint(value):
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if value:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


def field_varint(number, value):
    return varint((number << 3) | 0) + varint(value)


def field_bytes(number, data):
    if isinstance(data, str):
        data = data.encode("utf-8")
    return varint((number << 3) | 2) + varint(len(data)) + data


def parse_message(data):
    index = 0
    fields = []
    while index < len(data):
        key, index = read_varint(data, index)
        number, wire = key >> 3, key & 7
        if wire == 0:
            value, index = read_varint(data, index)
        elif wire == 1:
            value = data[index:index + 8]
            index += 8
        elif wire == 2:
            length, index = read_varint(data, index)
            value = data[index:index + length]
            index += length
            if len(value) != length:
                raise ValueError("truncated field")
        elif wire == 5:
            value = data[index:index + 4]
            index += 4
        else:
            raise ValueError(f"unsupported wire type {wire}")
        fields.append((number, wire, value))
    return fields


def field_value(fields, number, default=None):
    for field_number, _, value in fields:
        if field_number == number:
            return value
    return default


def scalar_string(value):
    return value.decode("utf-8", "replace") if isinstance(value, bytes) else ""


class WebSocketClient:
    def __init__(self, port):
        self.sock = socket.create_connection(("127.0.0.1", port), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        request = (
            "GET / HTTP/1.1\r\n"
            f"Host: 127.0.0.1:{port}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            "Sec-WebSocket-Version: 13\r\n\r\n"
        )
        self.sock.sendall(request.encode("ascii"))
        self.buffer = b""
        while b"\r\n\r\n" not in self.buffer:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ConnectionError("websocket handshake closed")
            self.buffer += chunk
        head, self.buffer = self.buffer.split(b"\r\n\r\n", 1)
        status_line = head.split(b"\r\n", 1)[0]
        if b" 101 " not in status_line + b" ":
            raise ConnectionError("websocket handshake failed")

    def _read_exact(self, count):
        while len(self.buffer) < count:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ConnectionError("websocket closed")
            self.buffer += chunk
        data, self.buffer = self.buffer[:count], self.buffer[count:]
        return data

    def _send_masked(self, opcode, payload):
        header = bytearray([0x80 | opcode])
        length = len(payload)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header += struct.pack("!H", length)
        else:
            header.append(0x80 | 127)
            header += struct.pack("!Q", length)
        mask = os.urandom(4)
        header += mask
        masked = bytes(byte ^ mask[index % 4] for index, byte in enumerate(payload))
        self.sock.sendall(bytes(header) + masked)

    def recv_binary(self):
        while True:
            first, second = self._read_exact(2)
            opcode = first & 0x0F
            masked = bool(second & 0x80)
            length = second & 0x7F
            if length == 126:
                length = struct.unpack("!H", self._read_exact(2))[0]
            elif length == 127:
                length = struct.unpack("!Q", self._read_exact(8))[0]
            mask = self._read_exact(4) if masked else None
            payload = self._read_exact(length)
            if mask:
                payload = bytes(byte ^ mask[index % 4] for index, byte in enumerate(payload))
            if opcode == 0x8:
                raise ConnectionError("websocket closed by daemon")
            if opcode == 0x9:
                self._send_masked(0xA, payload)
                continue
            if opcode in (0x1, 0x2):
                return payload

    def request(self, request_id, payload_field, payload):
        body = field_varint(1, request_id) + field_bytes(payload_field, payload)
        self._send_masked(0x2, body)
        while True:
            frame = parse_message(self.recv_binary())
            response = field_value(frame, 1)
            if response is None:
                continue
            fields = parse_message(response)
            if field_value(fields, 1, 0) != request_id:
                continue
            status = field_value(fields, 2, 0)
            error_code = field_value(fields, 4, 0)
            message = scalar_string(field_value(fields, 3, b""))
            if status != 1 or error_code != 0:
                raise DaemonError(message or f"waywallen error {error_code}", error_code)
            return fields

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


def path_keys(path):
    normalized = path.rstrip("/")
    keys = {normalized}
    try:
        keys.add(os.path.realpath(normalized))
    except OSError:
        pass
    return keys


def main():
    if len(sys.argv) < 3:
        return 2
    port = int(sys.argv[1])
    roots = sys.argv[2:]
    client = WebSocketClient(port)
    try:
        fields = client.request(1, 26, b"")
        covered = set()
        for number, _, value in parse_message(field_value(fields, 26, b"")):
            if number != 1:
                continue
            lib = parse_message(value)
            if scalar_string(field_value(lib, 3, b"")) != "wallpaper_engine":
                continue
            path = scalar_string(field_value(lib, 2, b""))
            if path:
                covered.update(path_keys(path))

        request_id = 2
        for root in roots:
            keys = path_keys(root)
            if keys & covered:
                print(f"present: {root}")
                continue
            payload = field_bytes(1, root) + field_bytes(2, "wallpaper_engine")
            for attempt in range(20):
                try:
                    client.request(request_id, 27, payload)
                    break
                except DaemonError as exc:
                    if exc.code == 202 and attempt < 19:
                        time.sleep(0.1)
                        continue
                    raise
            request_id += 1
            covered.update(keys)
            print(f"added: {root}")
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"waywallen steam libraries: {exc}", file=sys.stderr)
        sys.exit(1)
PY
    )"; then
        warn "Could not configure Waywallen Steam libraries."
        return 1
    fi

    while IFS= read -r line; do
        case "$line" in
            added:*)
                ok "Added Steam library to Waywallen: ${line#added: }"
                ;;
        esac
    done <<< "$result"
    return 0
}

apply_waywallen_config() {
    local rc=0
    apply_waywallen_shell_config || rc=1
    enable_waywallen_autostart || rc=1
    disable_skwd_walld
    configure_waywallen_plasma || true
    configure_waywallen_steam_libraries || true
    return "$rc"
}

ensure_waywallen() {
    if [[ "${BASE_DISTRO:-unknown}" != "arch" ]]; then
        return 2
    fi
    if ! waywallen_present; then
        install_waywallen_arch || return 1
    elif ! waywallen_owe_plugin_present; then
        install_waywallen_arch || true
    fi
    if ! waywallen_present; then
        warn "Waywallen installation failed."
        return 1
    fi
    if ! waywallen_owe_plugin_present; then
        warn "open-wallpaper-engine is missing; Wallpaper Engine scenes will not be available."
    fi
    if ! apply_waywallen_config; then
        warn "Waywallen was installed, but its Caelestia configuration could not be applied."
        return 1
    fi
    ok "Waywallen is installed and configured."
    return 0
}

fi
