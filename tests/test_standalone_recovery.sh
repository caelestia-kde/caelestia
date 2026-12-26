#!/usr/bin/env bash
# suite: fast
#
# Contracts for the standalone Rust recovery app: desktop entry, CLI guard,
# FD-safe auto-launch, autostart install escaping, uninstall cleanup, and
# download-first / build-from-source fallback in scripts/lib/recovery.sh.

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP="$REPO_ROOT/assets/caelestia-recovery.desktop"
CLI="$REPO_ROOT/src/bin/caelestia"
HEALTH="$REPO_ROOT/shell/scripts/shell-health.sh"
AUTOSTART="$REPO_ROOT/scripts/10-autostart.sh"
BUILD_SHELL="$REPO_ROOT/scripts/08-build-shell.sh"
RECOVERY_LIB="$REPO_ROOT/scripts/lib/recovery.sh"
UNINSTALL="$REPO_ROOT/uninstall.sh"
RELEASE_BUILD="$REPO_ROOT/.github/workflows/release-build.yml"
VERSION_RELEASE="$REPO_ROOT/.github/workflows/version-release.yml"

test_desktop_entry_is_visible_and_invokes_cli() {
    assert_file_exists "$DESKTOP"
    assert_file_contains "$DESKTOP" 'NoDisplay=false'
    assert_file_contains "$DESKTOP" 'Exec=caelestia recovery'
    assert_file_contains "$DESKTOP" 'Name=Caelestia Recovery'
}

test_cli_refuses_symlinked_recovery_binary() {
    local tmp bin target status out
    tmp="$(new_tmpdir)"
    bin="$tmp/bin"
    mkdir -p "$bin"
    target="$tmp/real-recovery"
    printf '#!/bin/sh\necho ran\n' > "$target"
    chmod +x "$target"
    ln -s "$target" "$bin/caelestia-recovery"

    out="$(CAELESTIA_BIN_DIR="$bin" bash "$CLI" recovery 2>&1)"
    status=$?
    assert_status 1 "$status" "symlinked recovery binary must be refused"
    assert_contains "$out" "symlinked recovery binary"
}

test_cli_forwards_auto_flag_to_recovery_binary() {
    local tmp bin out status
    tmp="$(new_tmpdir)"
    bin="$tmp/bin"
    mkdir -p "$bin"
    printf '#!/bin/sh\nprintf "args:%%s\\n" "$*"\n' > "$bin/caelestia-recovery"
    chmod +x "$bin/caelestia-recovery"

    out="$(CAELESTIA_BIN_DIR="$bin" bash "$CLI" recovery --auto 2>&1)"
    status=$?
    assert_status 0 "$status"
    assert_eq "args:--auto" "$out"
}

test_cli_ignores_directory_recovery_binary() {
    local tmp bin out status
    tmp="$(new_tmpdir)"
    bin="$tmp/bin"
    mkdir -p "$bin/caelestia-recovery"

    out="$(CAELESTIA_BIN_DIR="$bin" PATH="/usr/bin:/bin" bash "$CLI" recovery 2>&1)"
    status=$?
    assert_status 127 "$status" "directory must not be executed as recovery binary"
    assert_contains "$out" "not installed"
}

test_install_recovery_binary_refuses_symlink_target() {
    local tmp bin src victim helper_src status
    tmp="$(new_tmpdir)"
    bin="$tmp/bin"
    src="$tmp/src-recovery"
    victim="$tmp/victim"
    mkdir -p "$bin"
    printf '#!/bin/sh\necho new\n' > "$src"
    : > "$victim"
    ln -s "$victim" "$bin/caelestia-recovery"

    helper_src="$(extract_function "$RECOVERY_LIB" install_recovery_binary)"
    bash -c "
        install_bin_dir() { printf '%s\n' '$bin'; }
        warn() { printf '%s\n' \"\$*\"; }
        $helper_src
        install_recovery_binary '$src'
    " >/dev/null 2>&1
    status=$?
    assert_status 1 "$status" "install_recovery_binary must refuse symlink target"
    assert_eq "" "$(cat "$victim")" "symlink target must remain untouched"
}

test_shell_health_failed_launches_recovery_with_private_runtime_dir() {
    local tmp home rt state cfg bin log out mode
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    bin="$tmp/bin"
    log="$tmp/launch.log"
    mkdir -p "$home" "$rt" "$state" "$cfg" "$bin"
    : > "$cfg/shell.qml"
    printf '3|1700000000\n' > "$state/shell-streak"

    stub_bin "$bin" caelestia-recovery "printf 'recovered %s\n' \"\$*\" >> '$log'"
    stub_bin "$bin" notify-send "printf 'notify\n' >> '$log'"

    out="$(
        HOME="$home" \
        XDG_RUNTIME_DIR="$rt" \
        CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        WAYLAND_DISPLAY="wayland-1" \
        PATH="$bin:$PATH" \
        bash "$HEALTH" failed 2>&1
    )"
    assert_contains "$(cat "$log")" 'recovered --auto' "GUI failure launches recovery binary"
    assert_not_contains "$(cat "$log")" 'notify' "GUI recovery skips duplicate notification"
    assert_file_exists "$rt/caelestia/shell-failed-notified"
    mode="$(stat -c '%a' "$rt/caelestia")"
    assert_eq "700" "$mode" "private runtime dir must be 0700"
    assert_contains "$out" "did not start after 3 attempts"
}

test_shell_health_failed_falls_back_to_notify_without_gui() {
    local tmp home rt state cfg bin log
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    bin="$tmp/bin"
    log="$tmp/launch.log"
    mkdir -p "$home" "$rt" "$state" "$cfg" "$bin"
    : > "$cfg/shell.qml"
    printf '3|1700000000\n' > "$state/shell-streak"
    stub_bin "$bin" caelestia-recovery "printf 'recovered\n' >> '$log'"
    stub_bin "$bin" notify-send "printf 'notify\n' >> '$log'"

    HOME="$home" \
        XDG_RUNTIME_DIR="$rt" \
        CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        WAYLAND_DISPLAY="" \
        DISPLAY="" \
        PATH="$bin:$PATH" \
        bash "$HEALTH" failed >/dev/null 2>&1

    assert_contains "$(cat "$log")" 'notify' "headless failure falls back to notify-send"
    assert_not_contains "$(cat "$log")" 'recovered'
}

test_autostart_installs_escaped_recovery_desktop_entry() {
    local tmp home stub_dir desktop
    tmp="$(new_tmpdir)"
    home="$tmp/home&dir"
    stub_dir="$tmp/bin"
    mkdir -p "$home/.config/quickshell/caelestia" "$stub_dir"
    : > "$home/.config/quickshell/caelestia/shell.qml"
    stub_bin "$stub_dir" quickshell 'exit 0'
    stub_bin "$stub_dir" systemctl 'exit 0'

    HOME="$home" BUNDLE_DIR="$REPO_ROOT" PATH="$stub_dir:$PATH" \
        bash "$AUTOSTART" >/dev/null 2>&1

    desktop="$home/.local/share/applications/caelestia-recovery.desktop"
    assert_file_exists "$desktop"
    assert_file_contains "$desktop" "Exec=$home/.local/bin/caelestia recovery" \
        "ampersand in HOME must be escaped properly in sed replacement"
}

test_autostart_refuses_symlinked_recovery_desktop() {
    local tmp home stub_dir victim
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    stub_dir="$tmp/bin"
    victim="$tmp/victim"
    mkdir -p "$home/.config/quickshell/caelestia" "$home/.local/share/applications" "$stub_dir"
    : > "$home/.config/quickshell/caelestia/shell.qml"
    : > "$victim"
    ln -s "$victim" "$home/.local/share/applications/caelestia-recovery.desktop"
    stub_bin "$stub_dir" quickshell 'exit 0'
    stub_bin "$stub_dir" systemctl 'exit 0'

    HOME="$home" BUNDLE_DIR="$REPO_ROOT" PATH="$stub_dir:$PATH" \
        bash "$AUTOSTART" >/dev/null 2>&1
    assert_eq "" "$(cat "$victim")" "symlinked desktop entry target must not be overwritten"
}

test_shell_health_failed_falls_back_when_setsid_fails_and_rejects_dir() {
    local tmp home rt state cfg bin log
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    bin="$tmp/bin"
    log="$tmp/launch.log"
    mkdir -p "$home" "$rt" "$state" "$cfg" "$bin" "$tmp/execdir"
    : > "$cfg/shell.qml"
    printf '3|1700000000\n' > "$state/shell-streak"
    stub_bin "$bin" caelestia-recovery 'exit 0'
    stub_bin "$bin" systemd-run 'exit 1'
    stub_bin "$bin" setsid 'exit 1'
    stub_bin "$bin" notify-send "printf 'notify\n' >> '$log'"

    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" WAYLAND_DISPLAY="wayland-1" \
        PATH="$bin:$PATH" bash "$HEALTH" failed >/dev/null 2>&1
    assert_contains "$(cat "$log" 2>/dev/null)" 'notify' "failed setsid must fall back to notify-send"

    rm -f "$rt/caelestia/shell-failed-notified" "$log"
    stub_bin "$bin" systemd-run "printf 'systemd-run\n' >> '$log'"
    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" WAYLAND_DISPLAY="wayland-1" \
        CAELESTIA_RECOVERY_BIN="$tmp/execdir" PATH="$bin:$PATH" \
        bash "$HEALTH" failed >/dev/null 2>&1
    assert_not_contains "$(cat "$log" 2>/dev/null)" 'systemd-run' "directory must not be launched as recovery binary"
    assert_contains "$(cat "$log" 2>/dev/null)" 'notify' "rejected directory must fall back to notify-send"
}

test_shell_health_clear_does_not_create_runtime_dir() {
    local tmp home rt state cfg
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    mkdir -p "$home" "$rt" "$state" "$cfg"
    : > "$cfg/shell.qml"

    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" bash "$HEALTH" clear >/dev/null 2>&1
    assert_file_missing "$rt/caelestia" "clear must not create private runtime dir"
}

test_recovery_is_not_a_submodule() {
    assert_not_contains "$(cat "$REPO_ROOT/.gitmodules")" 'caelestia-kde/recovery.git' \
        "recovery must not be registered as a submodule"
    assert_not_contains "$(cat "$REPO_ROOT/.gitmodules")" 'src/recovery' \
        "src/recovery must not be listed in .gitmodules"
}

test_release_digest_for_url_supports_latest_and_tagged() {
    local tmp stub_curl log out
    tmp="$(new_tmpdir)"
    stub_curl="$tmp/curl"
    log="$tmp/curl.log"
    cat > "$stub_curl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB_CURL_LOG"
printf '{"assets":[{"name":"caelestia-recovery-x86_64","digest":"sha256:abc123"}]}\n'
EOF
    chmod +x "$stub_curl"

    out="$(STUB_CURL_LOG="$log" STUB_CURL="$stub_curl" bash -c "
        source '$REPO_ROOT/scripts/lib/download.sh'
        system_tool() {
            if [[ \"\$1\" == 'curl' ]]; then printf '%s\n' \"\$STUB_CURL\"; else command -v \"\$1\"; fi
        }
        release_digest_for_url 'https://github.com/caelestia-kde/recovery/releases/latest/download/caelestia-recovery-x86_64'
        release_digest_for_url 'https://github.com/caelestia-kde/recovery/releases/download/v1.0.0/caelestia-recovery-x86_64'
    ")"
    assert_contains "$(cat "$log")" 'https://api.github.com/repos/caelestia-kde/recovery/releases/latest'
    assert_contains "$(cat "$log")" 'https://api.github.com/repos/caelestia-kde/recovery/releases/tags/v1.0.0'
    if command -v jq >/dev/null 2>&1; then
        assert_contains "$out" 'sha256:abc123'
    fi
}

test_shell_health_failed_finds_user_local_binary_with_minimal_path() {
    local tmp home rt state cfg log
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    log="$tmp/launch.log"
    mkdir -p "$home/.local/bin" "$rt" "$state" "$cfg"
    : > "$cfg/shell.qml"
    printf '3|1700000000\n' > "$state/shell-streak"
    printf '#!/bin/sh\nprintf "launched %%s\\n" "$*" >> "%s"\n' "$log" > "$home/.local/bin/caelestia-recovery"
    chmod +x "$home/.local/bin/caelestia-recovery"

    env -i \
        HOME="$home" \
        XDG_RUNTIME_DIR="$rt" \
        CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        WAYLAND_DISPLAY="wayland-1" \
        PATH="/usr/bin:/bin" \
        bash "$HEALTH" failed >/dev/null 2>&1

    assert_contains "$(cat "$log" 2>/dev/null)" 'launched --auto' \
        "systemd minimal PATH must still find ~/.local/bin/caelestia-recovery"
}

test_shell_health_failed_uses_systemd_run_and_clears_marker() {
    local tmp home rt state cfg bin log
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    bin="$tmp/bin"
    log="$tmp/systemd-run.log"
    mkdir -p "$home" "$rt" "$state" "$cfg" "$bin"
    : > "$cfg/shell.qml"
    printf '3|1700000000\n' > "$state/shell-streak"
    stub_bin "$bin" caelestia-recovery 'exit 0'
    stub_bin "$bin" systemd-run "printf '%s\n' \"\$*\" >> '$log'"

    HOME="$home" \
        XDG_RUNTIME_DIR="$rt" \
        CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        WAYLAND_DISPLAY="wayland-1" \
        PATH="$bin:$PATH" \
        bash "$HEALTH" failed >/dev/null 2>&1

    assert_contains "$(cat "$log" 2>/dev/null)" '--user --collect --no-block'
    assert_contains "$(cat "$log" 2>/dev/null)" '--auto'
    assert_file_exists "$rt/caelestia/shell-failed-notified"

    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        bash "$HEALTH" healthy >/dev/null 2>&1
    assert_file_missing "$rt/caelestia/shell-failed-notified" "healthy must clear failed marker"

    : > "$rt/caelestia/shell-failed-notified"
    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        bash "$HEALTH" clear >/dev/null 2>&1
    assert_file_missing "$rt/caelestia/shell-failed-notified" "clear must clear failed marker"

    : > "$rt/caelestia/shell-failed-notified"
    HOME="$home" XDG_RUNTIME_DIR="$rt" CAELESTIA_HEALTH_DIR="$state" CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        bash "$HEALTH" safe-mode off >/dev/null 2>&1
    assert_file_missing "$rt/caelestia/shell-failed-notified" "safe-mode off must clear failed marker"
}

test_shell_health_failed_waits_for_safe_mode_threshold() {
    local tmp home rt state cfg bin log
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    rt="$tmp/runtime"
    state="$tmp/state"
    cfg="$tmp/cfg"
    bin="$tmp/bin"
    log="$tmp/launch.log"
    mkdir -p "$home" "$rt" "$state" "$cfg" "$bin"
    : > "$cfg/shell.qml"
    printf '2|1700000000\n' > "$state/shell-streak"
    stub_bin "$bin" caelestia-recovery "printf 'recovered\n' >> '$log'"
    stub_bin "$bin" notify-send "printf 'notify\n' >> '$log'"

    HOME="$home" \
        XDG_RUNTIME_DIR="$rt" \
        CAELESTIA_HEALTH_DIR="$state" \
        CAELESTIA_SHELL_CONFIG="$cfg/shell.qml" \
        WAYLAND_DISPLAY="wayland-1" \
        PATH="$bin:$PATH" \
        bash "$HEALTH" failed >/dev/null 2>&1

    assert_file_missing "$log" "must wait until SAFE_MODE_AFTER failed starts"
    assert_file_missing "$rt/caelestia/shell-failed-notified"
}

test_try_download_prebuilt_recovery_skips_matching_digest() {
    local tmp bin helper_src log out
    tmp="$(new_tmpdir)"
    bin="$tmp/bin"
    log="$tmp/calls.log"
    mkdir -p "$bin"
    printf 'existing' > "$bin/caelestia-recovery"

    local tag_fn helper_src
    tag_fn="$(extract_function "$RECOVERY_LIB" recovery_tag_valid)"
    helper_src="$(extract_function "$RECOVERY_LIB" try_download_prebuilt_recovery)"
    out="$(bash -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        uname() { printf 'x86_64\n'; }
        install_bin_dir() { printf '%s\n' '$bin'; }
        release_digest_for_url() { printf 'sha256:match\n'; }
        asset_matches_digest() { [[ \"\$2\" == 'sha256:match' ]]; }
        fetch_asset() { echo fetch >> '$log'; return 1; }
        fetch_verified_asset() { echo verify >> '$log'; return 1; }
        install_recovery_binary() { echo install >> '$log'; return 0; }
        skip() { echo \"SKIP:\$*\"; }
        info() { :; }
        warn() { :; }
        ok() { :; }
        $tag_fn
        $helper_src
        try_download_prebuilt_recovery
    ")"
    assert_contains "$out" 'SKIP:' "matching digest should skip re-download"
    assert_file_missing "$log" "fetch_asset must not run when digest matches"

    out="$(bash -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        uname() { printf 'x86_64\n'; }
        install_bin_dir() { printf '%s\n' '$bin'; }
        release_digest_for_url() { echo \"url:\$1\" >> '$log'; printf 'sha256:new\n'; }
        asset_matches_digest() { return 1; }
        fetch_asset() { echo fetch >> '$log'; return 0; }
        fetch_verified_asset() { echo \"verify:\$3\" >> '$log'; return 0; }
        install_recovery_binary() { echo install >> '$log'; return 0; }
        skip() { echo \"SKIP:\$*\"; }
        info() { :; }
        warn() { :; }
        ok() { :; }
        $tag_fn
        $helper_src
        try_download_prebuilt_recovery
    ")"
    assert_contains "$(cat "$log")" 'releases/download/v0.1.0/caelestia-recovery-x86_64' "default download must use pinned RECOVERY version"
    assert_contains "$(cat "$log")" 'fetch' "mismatched digest should download"
    assert_contains "$(cat "$log")" 'verify:sha256:new' "expected_digest should be reused"

    rm -f "$log"
    printf 'target' > "$tmp/target"
    ln -sf "$tmp/target" "$bin/caelestia-recovery"
    bash -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        uname() { printf 'x86_64\n'; }
        install_bin_dir() { printf '%s\n' '$bin'; }
        release_digest_for_url() { echo api >> '$log'; printf 'sha256:match\n'; }
        asset_matches_digest() { return 0; }
        fetch_asset() { echo fetch >> '$log'; return 1; }
        fetch_verified_asset() { :; }
        install_recovery_binary() { :; }
        skip() { :; }; info() { :; }; warn() { :; }; ok() { :; }
        $tag_fn
        $helper_src
        try_download_prebuilt_recovery
    " >/dev/null 2>&1 || true
    assert_not_contains "$(cat "$log")" 'api' "symlinked dest must not run pre-check API call"
    assert_contains "$(cat "$log")" 'fetch' "symlinked dest must not skip download"

    rm -f "$log" "$bin/caelestia-recovery"
    bash -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        uname() { printf 'x86_64\n'; }
        install_bin_dir() { printf '%s\n' '$bin'; }
        release_digest_for_url() { echo api >> '$log'; printf 'sha256:match\n'; }
        asset_matches_digest() { return 0; }
        fetch_asset() { echo fetch >> '$log'; return 1; }
        fetch_verified_asset() { :; }
        install_recovery_binary() { :; }
        skip() { :; }; info() { :; }; warn() { :; }; ok() { :; }
        $tag_fn
        $helper_src
        try_download_prebuilt_recovery
    " >/dev/null 2>&1 || true
    assert_not_contains "$(cat "$log")" 'api' "missing dest must not run pre-check API call"
    assert_contains "$(cat "$log")" 'fetch' "missing dest must download directly"
}

test_build_shell_and_release_workflows_ship_download_first_recovery() {
    assert_file_contains "$BUILD_SHELL" 'lib/recovery.sh'
    assert_file_contains "$BUILD_SHELL" 'install_recovery_app'
    assert_file_contains "$REPO_ROOT/.github/version.env" 'RECOVERY=v0.1.0'
    assert_file_contains "$RECOVERY_LIB" 'recovery_pinned_version'
    assert_file_contains "$RECOVERY_LIB" 'try_download_prebuilt_recovery'
    assert_file_contains "$RECOVERY_LIB" 'fetch_verified_asset "$url" "$tmp_bin"'
    assert_file_contains "$RECOVERY_LIB" 'install_recovery_build_deps'
    assert_file_contains "$RECOVERY_LIB" 'build_recovery_from_source'
    assert_file_contains "$RECOVERY_LIB" 'CAELESTIA_FORCE_BUILD_RECOVERY'
    assert_file_contains "$RECOVERY_LIB" 'CAELESTIA_SKIP_RECOVERY'
    assert_file_contains "$UNINSTALL" 'caelestia-recovery.desktop'
    assert_file_contains "$UNINSTALL" 'caelestia-recovery'
    assert_file_contains "$RECOVERY_LIB" 'https://github.com/caelestia-kde/recovery/releases/'
    assert_not_contains "$(cat "$RELEASE_BUILD")" 'build-recovery:'
    assert_not_contains "$(cat "$VERSION_RELEASE")" 'caelestia-recovery'
}

test_recovery_download_fallback_logic_prefers_release_then_source() {
    local helper_src out
    helper_src="$(extract_function "$RECOVERY_LIB" install_recovery_app)"
    assert_contains "$helper_src" 'try_download_prebuilt_recovery'
    assert_contains "$helper_src" 'build_recovery_from_source'

    out="$(bash -c "
        skip() { echo skip; }
        checkout_may_use_prebuilt() { return 0; }
        try_download_prebuilt_recovery() { echo downloaded; return 0; }
        build_recovery_from_source() { echo built; return 0; }
        $helper_src
        install_recovery_app
    ")"
    assert_eq "downloaded" "$out" "prebuilt download should win when available"

    out="$(bash -c "
        skip() { echo skip; }
        warn() { echo \"warn:\$*\"; }
        try_download_prebuilt_recovery() { echo dl-failed; return 1; }
        build_recovery_from_source() { echo built; return 0; }
        $helper_src
        install_recovery_app
    ")"
    assert_contains "$out" "built" "source build should run when download fails"

    out="$(CAELESTIA_OFFLINE=ON bash -c "
        skip() { echo skip; }
        warn() { echo \"warn:\$*\"; }
        try_download_prebuilt_recovery() { echo downloaded; return 0; }
        build_recovery_from_source() { echo built; return 0; }
        $helper_src
        install_recovery_app
    ")"
    assert_contains "$out" "warn:" "offline mode without source dir must warn and skip"
    assert_not_contains "$out" "downloaded" "offline mode must not download"
    assert_not_contains "$out" "built" "offline mode without source dir must not clone/build"

    out="$(CAELESTIA_FORCE_BUILD_RECOVERY=1 bash -c "
        skip() { echo skip; }
        warn() { echo \"warn:\$*\"; }
        try_download_prebuilt_recovery() { echo downloaded; return 0; }
        build_recovery_from_source() { echo built; return 0; }
        $helper_src
        install_recovery_app
    ")"
    assert_eq "built" "$out" "force build must skip download and build from source"
}

test_build_recovery_from_source_cleans_up_temp_clone() {
    local tmp cache local_rec tag_fn helper_src status leftover out
    tmp="$(new_tmpdir)"
    cache="$tmp/cache"
    local_rec="$tmp/local-rec"
    mkdir -p "$local_rec"
    printf '[workspace]\n' > "$local_rec/Cargo.toml"
    tag_fn="$(extract_function "$RECOVERY_LIB" recovery_tag_valid)"
    helper_src="$(extract_function "$RECOVERY_LIB" build_recovery_from_source)"

    XDG_CACHE_HOME="$cache" bash -euo pipefail -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        info() { :; }; warn() { :; }; ok() { :; }
        git() { printf 'cloned\n' > \"\${!#}/Cargo.toml\"; return 0; }
        caelestia_build() { return 1; }
        install_recovery_build_deps() { return 0; }
        install_recovery_binary() { return 0; }
        command() { return 0; }
        $tag_fn
        $helper_src
        build_recovery_from_source
    " >/dev/null 2>&1
    status=$?
    assert_status 1 "$status" "failed cargo build must return non-zero"
    leftover="$(find "$cache/caelestia-kde" -maxdepth 1 -name '.recovery-build.*' 2>/dev/null || true)"
    assert_eq "" "$leftover" "temp clone dir must be removed after failed build"

    out="$(CAELESTIA_RECOVERY_SOURCE_DIR="$local_rec" bash -euo pipefail -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        info() { :; }; warn() { :; }; ok() { echo \"OK:\$*\"; }
        caelestia_build() { return 0; }
        install_recovery_build_deps() { return 0; }
        install_recovery_binary() { return 0; }
        install_bin_dir() { printf '%s\n' '$tmp/bin'; }
        command() { return 0; }
        $tag_fn
        $helper_src
        build_recovery_from_source
    " 2>&1)"
    status=$?
    assert_status 0 "$status" "local CAELESTIA_RECOVERY_SOURCE_DIR build must succeed under set -euo pipefail"
    assert_contains "$out" "OK:" "ok message must print after local source build"

    for bad_tag in "--upload-pack=evil" "../evil" "release/1.0"; do
        XDG_CACHE_HOME="$cache" CAELESTIA_RECOVERY_TAG="$bad_tag" bash -euo pipefail -c "
            recovery_pinned_version() { printf 'v0.1.0\n'; }
            info() { :; }; warn() { :; }; ok() { :; }
            git() { echo \"SHOULD_NOT_RUN\"; return 0; }
            caelestia_build() { return 0; }
            install_recovery_build_deps() { return 0; }
            install_recovery_binary() { return 0; }
            command() { return 0; }
            $tag_fn
            $helper_src
            build_recovery_from_source
        " >/dev/null 2>&1
        status=$?
        assert_status 1 "$status" "invalid CAELESTIA_RECOVERY_TAG ($bad_tag) must be rejected"
    done

    out="$(XDG_CACHE_HOME="$cache" bash -euo pipefail -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        info() { :; }; warn() { :; }; ok() { :; }
        git() {
            echo \"CLONE:\$*\"
            printf 'cloned\n' > \"\${!#}/Cargo.toml\"
            return 0
        }
        caelestia_build() { return 1; }
        install_recovery_build_deps() { echo \"DEPS\"; return 0; }
        install_recovery_binary() { return 0; }
        command() { return 0; }
        $tag_fn
        $helper_src
        build_recovery_from_source
    " 2>&1 || true)"
    assert_contains "$out" "--branch v0.1.0" "source fallback must clone pinned RECOVERY version"
    assert_contains "$out" $'DEPS\nCLONE:' "build deps must install before git clone"

    out="$(XDG_CACHE_HOME="$cache" CAELESTIA_RECOVERY_TAG='v0.2.0' bash -euo pipefail -c "
        recovery_pinned_version() { printf 'v0.1.0\n'; }
        info() { :; }; warn() { :; }; ok() { :; }
        git() {
            echo \"CLONE:\$*\"
            printf 'cloned\n' > \"\${!#}/Cargo.toml\"
            return 0
        }
        caelestia_build() { return 1; }
        install_recovery_build_deps() { return 0; }
        install_recovery_binary() { return 0; }
        command() { return 0; }
        $tag_fn
        $helper_src
        build_recovery_from_source
    " 2>&1 || true)"
    assert_contains "$out" "--branch v0.2.0" "CAELESTIA_RECOVERY_TAG must override RECOVERY version"

    mkdir -p "$tmp/missing-env/.github"
    printf 'VERSION=v3.0.0\n' > "$tmp/missing-env/.github/version.env"
    local pin_fn
    pin_fn="$(extract_function "$RECOVERY_LIB" recovery_pinned_version)"
    XDG_CACHE_HOME="$cache" CAELESTIA_SOURCE_DIR="$tmp/missing-env" bash -euo pipefail -c "
        info() { :; }; warn() { :; }; ok() { :; }
        install_recovery_build_deps() { echo DEPS; return 0; }
        git() { echo GIT; return 0; }
        caelestia_build() { return 0; }
        install_recovery_binary() { return 0; }
        command() { return 0; }
        $pin_fn
        $tag_fn
        $helper_src
        build_recovery_from_source
    " >/dev/null 2>&1
    status=$?
    assert_status 1 "$status" "missing RECOVERY in version.env must fail closed"

    printf 'VERSION=v3.0.0\nRECOVERY=v0.9.9\n' > "$tmp/missing-env/.github/version.env"
    out="$(CAELESTIA_SOURCE_DIR="$tmp/missing-env" bash -euo pipefail -c "
        $pin_fn
        recovery_pinned_version
    ")"
    assert_eq "v0.9.9" "$out" "recovery_pinned_version must read RECOVERY from version.env"

    rm -f "$tmp/missing-env/.github/version.env"
    out="$(CAELESTIA_SOURCE_DIR="$tmp/missing-env" bash -euo pipefail -c "
        $pin_fn
        recovery_pinned_version
    ")"
    assert_eq "" "$out" "missing version.env must return empty without failing under set -euo pipefail"

    printf 'VERSION=v3.0.0\nRECOVERY=v0.1.0;id\n' > "$tmp/missing-env/.github/version.env"
    XDG_CACHE_HOME="$cache" CAELESTIA_SOURCE_DIR="$tmp/missing-env" bash -euo pipefail -c "
        info() { :; }; warn() { :; }; ok() { :; }
        install_recovery_build_deps() { echo DEPS; return 0; }
        git() { echo GIT; return 0; }
        caelestia_build() { return 0; }
        install_recovery_binary() { return 0; }
        command() { return 0; }
        $pin_fn
        $tag_fn
        $helper_src
        build_recovery_from_source
    " >/dev/null 2>&1
    status=$?
    assert_status 1 "$status" "malformed trailing RECOVERY suffix must be rejected"

    printf 'VERSION=v3.0.0\r\nRECOVERY=v0.9.9\r\n' > "$tmp/missing-env/.github/version.env"
    out="$(CAELESTIA_SOURCE_DIR="$tmp/missing-env" bash -euo pipefail -c "
        $pin_fn
        recovery_pinned_version
    ")"
    assert_eq "v0.9.9" "$out" "recovery_pinned_version must strip CRLF"

    local deps_fn pkgs_out
    deps_fn="$(extract_function "$RECOVERY_LIB" install_recovery_build_deps)"
    pkgs_out="$(BASE_DISTRO=debian bash -euo pipefail -c "
        info() { :; }; warn() { :; }
        command() { return 0; }
        install_if_missing() { echo \"\$1\"; }
        $deps_fn
        install_recovery_build_deps
    ")"
    assert_not_contains "$pkgs_out" "rustc" "existing cargo must not pull distro rustc"
    assert_contains "$pkgs_out" "libwayland-dev" "existing cargo must still ensure dev headers"
}

run_tests
