#!/usr/bin/env bash
# Removal layer for the uninstaller's system-level files. Decides whether a package
# manager still owns a path and sends the actual removal through the trusted root helper.
if [[ -z "${CAELESTIA_UNINSTALL_SYSTEM_SOURCED:-}" ]]; then
CAELESTIA_UNINSTALL_SYSTEM_SOURCED=1

package_owns_path() {
    local path="$1" owner=""
    case "${BASE_DISTRO:-}" in
        arch)
            owner="$(pacman -Qo -- "$path" 2>/dev/null || true)"
            ;;
        fedora)
            owner="$(rpm -qf -- "$path" 2>/dev/null || true)"
            ;;
        debian)
            owner="$(dpkg -S -- "$path" 2>/dev/null || true)"
            ;;
    esac
    [[ "$owner" == *caelestia* ]]
}

system_path_contains() {
    local path="$1" needle="$2"
    if [[ "$(id -u)" -eq 0 ]]; then
        grep -Fqx -- "$needle" "$path" 2>/dev/null
        return
    fi
    caelestia_run_root_helper contains "$needle" "$path"
}

# Removes a file or tree unless a package manager still owns it. Outcome messages come
# from here, so call sites no longer need to inspect the filesystem afterwards.
_remove_system_path() {
    local recursive="$1" path="$2"
    if [[ "$path" == /usr/* ]] && package_owns_path "$path"; then
        if [[ "$recursive" == "1" ]]; then
            skip "Kept package-managed directory: $path"
        else
            skip "Kept package-managed file: $path"
        fi
        return 0
    fi
    if ! caelestia_run_root_helper remove "$path" "$recursive"; then
        warn "Could not remove $path"
        return 1
    fi
    ok "Removed $path"
}

remove_system_file() {
    _remove_system_path 0 "$1"
}

remove_system_tree() {
    _remove_system_path 1 "$1"
}

# Strips the login-screen posthooks the installer added to the shell's cli.json, leaving
# any hook the user wrote themselves.
remove_cli_posthooks() {
    local cli_json="$HOME/.config/caelestia/cli.json"
    [[ -f "$cli_json" ]] || return 0
    command -v python3 &>/dev/null || return 0
    if python3 - "$cli_json" <<'PYEOF'
import json, sys, os, re
cli_path = sys.argv[1]
if not os.path.exists(cli_path):
    sys.exit(0)
with open(cli_path) as f:
    config = json.load(f)
if not isinstance(config, dict):
    print(f"{cli_path} does not hold a JSON object", file=sys.stderr)
    sys.exit(3)
changed = False
ours = re.compile(
    r'\s*&&\s*sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook'
    r'|sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook\s*&&\s*'
    r'|sudo\s+(?:-\S+\s+)*\S*(?:sync\.sh|caelestia-greeter-sync)\s+--posthook'
)
for section in ("wallpaper", "theme"):
    block = config.get(section)
    if not isinstance(block, dict):
        continue
    hook = block.get("postHook", "")
    if not hook:
        continue
    cleaned = ours.sub('', hook).strip()
    if cleaned != hook:
        changed = True
        if cleaned:
            block["postHook"] = cleaned
        else:
            del block["postHook"]
if changed:
    with open(cli_path, "w") as f:
        json.dump(config, f, indent=4)
PYEOF
    then
        ok "Removed SDDM posthooks from cli.json"
    else
        warn "Could not edit $cli_json; remove the Caelestia postHooks from it by hand."
    fi
}

remove_system_files() {
    if [[ -f /etc/keyd/quickshell.conf ]]; then
        remove_system_file /etc/keyd/quickshell.conf
        caelestia_run_root_helper remove /etc/keyd 1 2>/dev/null || true
    fi

    local uinput_rule
    local uinput_rule_line='KERNEL=="uinput", MODE="0600", OPTIONS+="static_node=uinput", TAG+="uaccess"'
    for uinput_rule in /etc/udev/rules.d/70-uinput.rules /etc/udev/rules.d/80-uinput.rules; do
        [[ -f "$uinput_rule" ]] || continue
        if system_path_contains "$uinput_rule" "$uinput_rule_line"; then
            remove_system_file "$uinput_rule"
            caelestia_sudo udevadm control --reload-rules 2>/dev/null || true
        else
            skip "Left $(basename "$uinput_rule") alone: it is not the rule the installer writes"
        fi
    done

    local ccache_flag="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/ccache-enabled"
    if [[ -f "$ccache_flag" ]] && [[ -f /etc/makepkg.conf ]]; then
        if caelestia_run_root_helper edit-ccache /etc/makepkg.conf; then
            rm -f "$ccache_flag"
            ok "Reverted ccache in /etc/makepkg.conf"
        else
            warn "Could not revert ccache in /etc/makepkg.conf; retaining ownership marker."
        fi
    fi

    if [[ -f /etc/sudoers.d/ydotoold-nopasswd ]]; then
        remove_system_file /etc/sudoers.d/ydotoold-nopasswd
    fi
    if [[ -f /etc/sudoers.d/caelestia-sddm-sync ]]; then
        remove_system_file /etc/sudoers.d/caelestia-sddm-sync
    fi

    if [[ -d /usr/share/sddm/themes/caelestia ]]; then
        remove_system_tree /usr/share/sddm/themes/caelestia
    fi
    if [[ -d /usr/share/fonts/caelestia ]]; then
        remove_system_tree /usr/share/fonts/caelestia
    fi

    local dropin
    for dropin in /etc/sddm.conf.d/caelestia.conf /etc/sddm.conf.d/zz-caelestia.conf; do
        if [[ -f "$dropin" ]]; then
            remove_system_file "$dropin"
        fi
    done

    local sddm_conf_backup="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/sddm.conf.theme-current"
    if command -v kwriteconfig6 >/dev/null 2>&1; then
        if [[ -f "$sddm_conf_backup" ]]; then
            local previous_current
            previous_current="$(cat "$sddm_conf_backup")"
            if [[ "$previous_current" == "#none" ]]; then
                caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current --delete 2>/dev/null || true
                ok "Removed the login screen theme selection from /etc/sddm.conf"
            else
                caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current "$previous_current" 2>/dev/null || true
                ok "Restored the login screen theme in /etc/sddm.conf (${previous_current})"
            fi
            rm -f "$sddm_conf_backup"
        elif [[ "$(kreadconfig6 --file /etc/sddm.conf --group Theme --key Current 2>/dev/null || true)" == "caelestia" ]]; then
            caelestia_sudo kwriteconfig6 --file /etc/sddm.conf --group Theme --key Current --delete 2>/dev/null || true
            ok "Removed the login screen theme selection from /etc/sddm.conf"
        fi
    fi

    if [[ -f /usr/local/bin/caelestia-greeter-sync ]]; then
        remove_system_file /usr/local/bin/caelestia-greeter-sync
    fi

    local breeze_theme_state="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia/breeze-theme.conf.orig"
    if regular_file "$breeze_theme_state" && [[ -s "$breeze_theme_state" ]]; then
        if [[ -f /usr/share/sddm/themes/breeze/theme.conf ]] &&
           privileged_copy_file "$breeze_theme_state" /usr/share/sddm/themes/breeze/theme.conf 0644 2>/dev/null; then
            rm -f "$breeze_theme_state"
            ok "Restored the stock Breeze login screen configuration"
        else
            warn "Could not restore /usr/share/sddm/themes/breeze/theme.conf (saved copy: $breeze_theme_state)"
        fi
    fi

    local face_pam_marker='# Managed by Caelestia face authentication setup.'
    if [[ -f /etc/pam.d/kde-face ]] &&
        system_path_contains /etc/pam.d/kde-face "$face_pam_marker"; then
        remove_system_file /etc/pam.d/kde-face
    fi

    if [[ -d /usr/lib/caelestia ]]; then
        remove_system_tree /usr/lib/caelestia
    fi

    if [[ -f /etc/yum.repos.d/home:luisbocanegra.repo ]]; then
        remove_system_file "/etc/yum.repos.d/home:luisbocanegra.repo"
    fi

    if [[ -f /etc/plasmalogin.conf ]] && command -v kwriteconfig6 >/dev/null 2>&1; then
        caelestia_sudo kwriteconfig6 --file /etc/plasmalogin.conf --group Greeter --group Wallpaper --group org.kde.image --group General --key Image --delete 2>/dev/null || true
        ok "Removed the login screen wallpaper from /etc/plasmalogin.conf"
    fi

    local plasmalogin_home file scheme
    plasmalogin_home="$(getent passwd plasmalogin | cut -d: -f6)"
    if [[ "$plasmalogin_home" == /var/lib/plasmalogin ]]; then
        if [[ -d "$plasmalogin_home/wallpapers/caelestia" ]]; then
            remove_system_tree "$plasmalogin_home/wallpapers/caelestia"
        fi
        for file in kdeglobals plasmarc kxkbrc kcminputrc plasma-localerc; do
            [[ -f "$plasmalogin_home/.config/$file" ]] && remove_system_file "$plasmalogin_home/.config/$file"
        done
        if [[ -d "$plasmalogin_home/.local/share/color-schemes" ]]; then
            for scheme in "$plasmalogin_home/.local/share/color-schemes/Matugen"*.colors; do
                [[ -f "$scheme" ]] && remove_system_file "$scheme"
            done
            ok "Removed the login screen's copies of the colour schemes"
        fi
    fi

    remove_cli_posthooks

    rm -f "$HOME/.config/caelestia/templates/sddm-theme.conf"

    local link
    for link in /usr/local/bin/sass /usr/local/bin/qdbus6 /usr/local/bin/caelestia /usr/local/bin/wl-clip-persist /usr/local/bin/gpu-screen-recorder; do
        if [[ -L "$link" ]]; then
            remove_system_file "$link"
        fi
    done

    local plugin_root effect_rel effect_lib
    while IFS= read -r plugin_root; do
        for effect_rel in \
            kwin/effects/plugins/kwin_workspace_tracker.so \
            kwin/effects/plugins/kwin4_effect_shapecorners.so \
            kwin/effects/configs/kwin_shapecorners_config.so; do
            effect_lib="$plugin_root/$effect_rel"
            if [[ -f "$effect_lib" ]]; then
                remove_system_file "$effect_lib"
            fi
        done
    done < <(kwin_plugin_roots)

    local rounded_corner_mo
    for rounded_corner_mo in /usr/share/locale/*/LC_MESSAGES/kcmcorners.mo; do
        if [[ -f "$rounded_corner_mo" ]]; then
            remove_system_file "$rounded_corner_mo"
        fi
    done

    local rounded_corner_shader
    for rounded_corner_shader in /usr/share/kwin/shaders/shapecorners.frag /usr/share/kwin/shaders/shapecorners_core.frag; do
        if [[ -f "$rounded_corner_shader" ]]; then
            remove_system_file "$rounded_corner_shader"
        fi
    done

    if groups "$(id -un)" | grep -q '\binput\b'; then
        caelestia_sudo gpasswd -d "$(id -un)" input 2>/dev/null || \
            warn "Could not remove the user from input group. Run: sudo gpasswd -d $(id -un) input"
        ok "Removed $(id -un) from 'input' group (takes effect on next login)"
    fi
}

fi