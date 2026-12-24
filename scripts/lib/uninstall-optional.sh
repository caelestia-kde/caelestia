#!/usr/bin/env bash
# Optional components (11-optional-apps.sh) write their own files. The uninstaller removes
# the ones the installer left unmodified and the artifacts it downloaded or owns outright.
if [[ -z "${CAELESTIA_UNINSTALL_OPTIONAL_SOURCED:-}" ]]; then
CAELESTIA_UNINSTALL_OPTIONAL_SOURCED=1

remove_optional_file() {
    local target="$1" label stamp
    [[ -f "$target" ]] || return 0
    label="${target#"$HOME"/}"
    label="optional_${label//\//_}"
    stamp="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde/deployed/$label.sha256"
    if [[ -s "$stamp" ]] && [[ "$(config_checksum "$target")" == "$(cat "$stamp")" ]]; then
        rm -f "$target"
        ok "Removed optional file: ${target/#$HOME/~}"
    fi
}

remove_optional_components() {
    local cfgdir profile
    for cfgdir in Code VSCodium; do
        remove_optional_file "$HOME/.config/$cfgdir/User/settings.json"
        remove_optional_file "$HOME/.config/$cfgdir/User/keybindings.json"
    done
    remove_optional_file "$HOME/.config/zed/keymap.json"
    remove_optional_file "$HOME/.config/zed/settings.json"
    remove_optional_file "$HOME/.config/spicetify/Themes/caelestia/user.css"
    if [[ -d "$HOME/.config/spicetify/Themes/caelestia" ]] &&
        [[ -z "$(find "$HOME/.config/spicetify/Themes/caelestia" -mindepth 1 -maxdepth 1 | head -n 1)" ]]; then
        rmdir "$HOME/.config/spicetify/Themes/caelestia" 2>/dev/null || true
    fi
    if [[ -d "$HOME/.mozilla/firefox" ]]; then
        for profile in "$HOME/.mozilla/firefox"/*.default "$HOME/.mozilla/firefox"/*.default-release \
            "$HOME/.mozilla/firefox"/*.default-esr; do
            [[ -d "$profile" ]] || continue
            remove_optional_file "$profile/user.js"
            remove_optional_file "$profile/chrome/userChrome.css"
        done
    fi
    if [[ -f "$HOME/.local/bin/todoist.AppImage" ]]; then
        rm -f "$HOME/.local/bin/todoist.AppImage"
        ok "Removed optional app: ~/.local/bin/todoist.AppImage"
    fi
}

fi
