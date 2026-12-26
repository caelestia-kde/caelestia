#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/privileges.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/install-fs.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/root-helper.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/prebuilt-shell.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/shell-process.sh"

make_fixture() {
    local tmp="$1"
    mkdir -p "$tmp/src/contents" "$tmp/dest"
    printf 'new-greeter\n' > "$tmp/src/metadata.json"
    printf 'body\n' > "$tmp/src/contents/Main.qml"
    printf 'old-greeter\n' > "$tmp/dest/metadata.json"
}

test_atomic_replace_tree_swaps_in_the_new_tree() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    atomic_replace_tree "$tmp/src" "$tmp/dest" metadata.json
    status=$?

    assert_status 0 "$status" "replacing a healthy tree should succeed"
    assert_eq "new-greeter" "$(cat "$tmp/dest/metadata.json")" "destination should hold the new tree"
    assert_file_exists "$tmp/dest/contents/Main.qml"
}

test_atomic_replace_tree_keeps_destination_when_copy_is_incomplete() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    atomic_replace_tree "$tmp/src" "$tmp/dest" does-not-exist.json
    status=$?

    assert_status 1 "$status" "an incomplete source should be rejected"
    assert_eq "old-greeter" "$(cat "$tmp/dest/metadata.json")" "destination should be left untouched"
}

test_atomic_replace_tree_keeps_destination_when_source_is_missing() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    atomic_replace_tree "$tmp/absent" "$tmp/dest"
    status=$?

    assert_status 1 "$status" "a missing source should be rejected"
    assert_eq "old-greeter" "$(cat "$tmp/dest/metadata.json")" "destination should be left untouched"
}

test_atomic_replace_tree_creates_a_missing_destination() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    atomic_replace_tree "$tmp/src" "$tmp/fresh/nested/dest" metadata.json
    status=$?

    assert_status 0 "$status" "a fresh install should succeed"
    assert_eq "new-greeter" "$(cat "$tmp/fresh/nested/dest/metadata.json")" "destination should be created"
}

test_atomic_replace_tree_leaves_no_staging_directories() {
    local tmp status leftovers
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    atomic_replace_tree "$tmp/src" "$tmp/dest" metadata.json
    status=$?
    assert_status 0 "$status" "replacing a healthy tree should succeed"

    atomic_replace_tree "$tmp/src" "$tmp/dest" does-not-exist.json >/dev/null 2>&1

    leftovers="$(compgen -G "$tmp/.dest.*" || true)"
    assert_eq "" "$leftovers" "staging directories should not outlive the call"
}

test_snapshot_dir_copies_the_tree_and_reports_the_path() {
    local tmp status dest
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    dest="$(snapshot_dir "$tmp/src" "$tmp/backups" "quickshell-caelestia" 3)"
    status=$?

    assert_status 0 "$status" "snapshotting an existing directory should succeed"
    assert_eq "new-greeter" "$(cat "$dest/metadata.json")" "snapshot should hold a copy of the source"
    assert_eq "$tmp/backups" "$(dirname "$dest")" "snapshot should live under the requested root"
    assert_contains "$(basename "$dest")" "quickshell-caelestia-" "snapshot name should carry the requested prefix"
}

test_snapshot_dir_reports_nothing_when_there_is_nothing_to_snapshot() {
    local tmp status dest
    tmp="$(new_tmpdir)"

    dest="$(snapshot_dir "$tmp/absent" "$tmp/backups" "quickshell-caelestia" 3)"
    status=$?

    assert_status 1 "$status" "a missing source directory is not an error worth a snapshot"
    assert_eq "" "$dest" "no path should be reported when nothing was copied"
}

test_snapshot_dir_keeps_only_the_requested_number_of_snapshots() {
    local tmp status i remaining
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    for i in 1 2 3 4 5; do
        printf 'revision-%s\n' "$i" > "$tmp/src/metadata.json"
        snapshot_dir "$tmp/src" "$tmp/backups" "quickshell-caelestia" 3 >/dev/null
    done
    status=$?

    assert_status 0 "$status" "repeated snapshots should succeed"
    remaining="$(compgen -G "$tmp/backups/quickshell-caelestia-*" | wc -l | tr -d ' ')"
    assert_eq "3" "$remaining" "pruning should keep exactly three snapshots"
}

test_snapshot_dir_keeps_the_newest_snapshot_when_pruning() {
    local tmp newest
    tmp="$(new_tmpdir)"
    make_fixture "$tmp"

    snapshot_dir "$tmp/src" "$tmp/backups" "quickshell-caelestia" 2 >/dev/null
    printf 'revision-2\n' > "$tmp/src/metadata.json"
    newest="$(snapshot_dir "$tmp/src" "$tmp/backups" "quickshell-caelestia" 2)"

    assert_file_exists "$newest"
    assert_eq "revision-2" "$(cat "$newest/metadata.json")" "pruning should never remove the newest snapshot"
}

test_wait_for_nonempty_file_returns_immediately_when_it_is_there() {
    local tmp status
    tmp="$(new_tmpdir)"
    printf 'scheme\n' > "$tmp/scheme.json"

    wait_for_nonempty_file "$tmp/scheme.json" 0
    status=$?

    assert_status 0 "$status" "an existing file should not be waited on"
}

test_wait_for_nonempty_file_times_out_on_a_missing_file() {
    local tmp status
    tmp="$(new_tmpdir)"

    wait_for_nonempty_file "$tmp/absent.json" 0
    status=$?

    assert_status 1 "$status" "a file that never arrives should report a timeout"
}

test_wait_for_nonempty_file_treats_an_empty_file_as_absent() {
    local tmp status
    tmp="$(new_tmpdir)"
    : > "$tmp/scheme.json"

    wait_for_nonempty_file "$tmp/scheme.json" 0
    status=$?

    assert_status 1 "$status" "a truncated file is not yet usable"
}

test_wait_for_nonempty_file_returns_once_the_file_lands() {
    local tmp status
    tmp="$(new_tmpdir)"

    ( sleep 1; printf 'scheme\n' > "$tmp/scheme.json" ) &
    wait_for_nonempty_file "$tmp/scheme.json" 5
    status=$?
    wait

    assert_status 0 "$status" "the wait should end as soon as the file is written"
}

test_validate_install_manifest_accepts_a_complete_tree() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root/usr/bin"
    : > "$tmp/root/usr/bin/app"
    printf '/usr/bin/app\n' > "$tmp/manifest.txt"

    validate_install_manifest "$tmp/manifest.txt" "$tmp/root"
    status=$?

    assert_status 0 "$status" "a manifest whose paths all exist should pass"
}

test_validate_install_manifest_rejects_a_missing_path() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root/usr/bin"
    : > "$tmp/root/usr/bin/app"
    printf '/usr/bin/app\n/usr/bin/absent\n' > "$tmp/manifest.txt"

    validate_install_manifest "$tmp/manifest.txt" "$tmp/root" 2>/dev/null
    status=$?

    assert_status 1 "$status" "a manifest referencing a missing path should fail"
}

test_validate_install_manifest_rejects_vcs_metadata() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root/usr/share/.git"
    : > "$tmp/root/usr/share/.git/config"
    printf '/usr/share/.git/config' > "$tmp/manifest.txt"

    validate_install_manifest "$tmp/manifest.txt" "$tmp/root" 2>/dev/null
    status=$?

    assert_status 1 "$status" "VCS metadata must not be accepted in the package manifest"
}

test_validate_install_manifest_rejects_a_missing_manifest() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root"

    validate_install_manifest "$tmp/absent.txt" "$tmp/root" 2>/dev/null
    status=$?

    assert_status 1 "$status" "a missing manifest should fail"
}

test_validate_install_manifest_checks_the_unterminated_last_entry() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root/usr/bin"
    : > "$tmp/root/usr/bin/app"
    printf '/usr/bin/app\n/usr/bin/absent' > "$tmp/manifest.txt"

    validate_install_manifest "$tmp/manifest.txt" "$tmp/root" 2>/dev/null
    status=$?

    assert_status 1 "$status" "the final entry must be checked even without a trailing newline"
}

test_validate_install_manifest_accepts_a_cmake_shaped_manifest() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/root/usr/share/caelestia/src"
    : > "$tmp/root/usr/share/caelestia/src/hyprland.conf"
    : > "$tmp/root/usr/share/caelestia/src/starship.toml"
    printf '/usr/share/caelestia/src/hyprland.conf\n/usr/share/caelestia/src/starship.toml' \
        > "$tmp/manifest.txt"

    validate_install_manifest "$tmp/manifest.txt" "$tmp/root"
    status=$?

    assert_status 0 "$status" "a CMake-shaped manifest of existing files should pass"
}

make_prune_fixture() {
    local tmp="$1"
    mkdir -p "$tmp/root/services" "$tmp/root/modules/x" \
        "$tmp/root/assets/icons/yet-another-monochrome-icon-set/actions" \
        "$tmp/root/assets/fonts"

    printf 'new\n' > "$tmp/root/services/Audio.qml"
    printf 'stale\n' > "$tmp/root/services/Stale.qml"
    printf 'old\n' > "$tmp/root/modules/x/Old.qml"
    printf 'icon\n' > "$tmp/root/assets/icons/yet-another-monochrome-icon-set/actions/a.svg"
    printf 'mine\n' > "$tmp/root/assets/fonts/MyFont.ttf"
    printf 'state\n' > "$tmp/root/.current_commit"

    printf '%s/services/Audio.qml\n' "$tmp/root" > "$tmp/listing.txt"
}

test_prune_install_root_removes_what_the_artifact_no_longer_ships() {
    local tmp status pruned
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"

    pruned="$(prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root")"
    status=$?

    assert_status 0 "$status" "a prune of a readable tree should succeed"
    assert_contains "$pruned" "services/Stale.qml" "the unshipped file is reported"
    assert_file_missing "$tmp/root/services/Stale.qml"
    assert_file_exists "$tmp/root/services/Audio.qml"
    rm -rf "$tmp"
}

test_prune_install_root_keeps_what_the_artifact_does_not_own() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root" \
        assets/fonts assets/icons/yet-another-monochrome-icon-set .current_commit >/dev/null
    status=$?

    assert_status 0 "$status" "the prune should succeed"
    assert_file_exists "$tmp/root/assets/fonts/MyFont.ttf"
    assert_file_exists "$tmp/root/assets/icons/yet-another-monochrome-icon-set/actions/a.svg"
    assert_file_exists "$tmp/root/.current_commit"
    rm -rf "$tmp"
}

test_prune_install_root_drops_a_directory_the_artifact_dropped() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root" >/dev/null
    status=$?

    assert_status 0 "$status" "the prune should succeed"
    assert_file_missing "$tmp/root/modules/x/Old.qml"
    assert_file_missing "$tmp/root/modules/x"
    assert_is_dir "$tmp/root/services"
    rm -rf "$tmp"
}

test_prune_install_root_removes_dangling_symlinks() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"
    ln -s /nonexistent/target "$tmp/root/services/Gone.qml"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root" >/dev/null
    status=$?

    assert_status 0 "$status" "the prune should succeed"
    assert_file_missing "$tmp/root/services/Gone.qml"
    rm -rf "$tmp"
}

test_prune_install_root_only_counts_paths_under_the_prefix() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"
    mkdir -p "$tmp/elsewhere/services"
    printf 'other tree\n' > "$tmp/elsewhere/services/Stale.qml"
    printf '%s/services/Audio.qml\n%s/elsewhere/services/Stale.qml\n' \
        "$tmp/root" "$tmp" > "$tmp/listing.txt"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root" >/dev/null
    status=$?

    assert_status 0 "$status" "the prune should succeed"
    assert_file_missing "$tmp/root/services/Stale.qml" \
        "an entry under another prefix must not protect a file in the config tree"
    assert_file_exists "$tmp/elsewhere/services/Stale.qml" \
        "the prune must not reach outside the config tree"
    rm -rf "$tmp"
}

test_prune_install_root_reads_an_unterminated_last_entry() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"
    printf '%s/services/Audio.qml\n%s/services/Last.qml' "$tmp/root" "$tmp/root" > "$tmp/listing.txt"
    printf 'new\n' > "$tmp/root/services/Last.qml"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "$tmp/root" >/dev/null
    status=$?

    assert_status 0 "$status" "the prune should succeed"
    assert_file_exists "$tmp/root/services/Last.qml"
    rm -rf "$tmp"
}

test_prune_install_root_accepts_a_release_archive_listing() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"
    printf 'quickshell/\nquickshell/caelestia/\nquickshell/caelestia/services/\n' > "$tmp/listing.txt"
    printf 'quickshell/caelestia/services/Audio.qml\nquickshell/caelestia/assets/\nbin/caelestia\n' >> "$tmp/listing.txt"

    prune_install_root "$tmp/root" "$tmp/listing.txt" "quickshell/caelestia" >/dev/null
    status=$?

    assert_status 0 "$status" "an archive listing names the root and its directories too"
    assert_file_exists "$tmp/root/services/Audio.qml"
    assert_file_missing "$tmp/root/services/Stale.qml"
    assert_is_dir "$tmp/root/assets" "a directory the archive ships stays even once it is empty"
    rm -rf "$tmp"
}

test_prune_install_root_fails_without_a_listing() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"

    prune_install_root "$tmp/root" "$tmp/absent.txt" "$tmp/root" >/dev/null 2>&1
    status=$?

    assert_status 1 "$status" "an unreadable artifact listing should fail"
    assert_file_exists "$tmp/root/services/Stale.qml"
    rm -rf "$tmp"
}

test_prune_install_root_tolerates_a_missing_root() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_prune_fixture "$tmp"

    prune_install_root "$tmp/absent" "$tmp/listing.txt" "$tmp/root" >/dev/null 2>&1
    status=$?

    assert_status 0 "$status" "a config directory that was never created has nothing to prune"
    rm -rf "$tmp"
}

caelestia_sudo() { "$@"; }

make_stage_fixture() {
    local tmp="$1"
    mkdir -p "$tmp/stage/usr/share/app" "$tmp/dest"
    printf '#!/bin/sh\n' > "$tmp/stage/usr/share/app/run"
    chmod 0755 "$tmp/stage/usr/share/app/run"
    printf 'data\n' > "$tmp/stage/usr/share/app/data.txt"
}

test_install_prebuilt_archive_keeps_the_old_install_when_staging_fails() {
    local tmp status archive listing
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home/.local/bin" "$tmp/home/.local/lib/caelestia" \
        "$tmp/home/.config/quickshell/caelestia" "$tmp/archive/bin" \
        "$tmp/archive/lib/caelestia" "$tmp/archive/quickshell/caelestia"
    printf 'old-cli\n' > "$tmp/home/.local/bin/caelestia"
    printf 'old-data\n' > "$tmp/home/.local/lib/caelestia/version"
    printf 'old-config\n' > "$tmp/home/.config/quickshell/caelestia/shell.qml"
    printf 'new-cli\n' > "$tmp/archive/bin/caelestia"
    printf 'new-data\n' > "$tmp/archive/lib/caelestia/version"
    printf 'new-config\n' > "$tmp/archive/quickshell/caelestia/shell.qml"
    archive="$tmp/prebuilt.tar.gz"
    tar -C "$tmp/archive" -czf "$archive" bin lib quickshell
    listing="$tmp/listing.txt"
    tar -tzf "$archive" > "$listing"

    # A mover that fails after the archive is staged must not leave a half-installed home.
    local fail_mover="$tmp/fail-mover.sh"
    cat > "$fail_mover" <<'EOF'
#!/usr/bin/env bash
printf 'mover=%s %s\n' "$1" "$2" >> "$MOVED_LOG"
exit 1
EOF
    chmod +x "$fail_mover"

    MOVED_LOG="$tmp/mover.log" \
        install_prebuilt_archive "$archive" "$listing" "$tmp/home" "$tmp/archive-helper" "$fail_mover"
    status=$?

    assert_status 1 "$status" "a failed prebuilt install should be reported"
    assert_contains "$(cat "$tmp/mover.log" 2>/dev/null)" "mover=$tmp/archive-helper $tmp/home" \
        "the mover should receive the staging directory and the home it replaces"
    assert_eq "old-cli" "$(cat "$tmp/home/.local/bin/caelestia")" \
        "a failed mover must not remove the previous install"
    rm -rf "$tmp"
}

test_prebuilt_install_rolls_back_every_swapped_entry_on_failure() {
    local tmp home status archive listing
    tmp="$(new_tmpdir)"
    home="$tmp/home"
    mkdir -p "$home/.local/bin" "$home/.local/lib/caelestia" \
        "$home/.config/quickshell/caelestia" "$tmp/archive/bin" \
        "$tmp/archive/lib/caelestia" "$tmp/archive/lib/qt6/qml/Caelestia" \
        "$tmp/archive/quickshell/caelestia"
    printf 'old-cli\n' > "$home/.local/bin/caelestia"
    printf 'old-tool\n' > "$home/.local/bin/myTool"
    printf 'old-data\n' > "$home/.local/lib/caelestia/version"
    printf 'old-config\n' > "$home/.config/quickshell/caelestia/shell.qml"
    printf 'new-cli\n' > "$tmp/archive/bin/caelestia"
    printf 'new-data\n' > "$tmp/archive/lib/caelestia/version"
    printf 'new-qml\n' > "$tmp/archive/lib/qt6/qml/Caelestia/qmldir"
    printf 'new-config\n' > "$tmp/archive/quickshell/caelestia/theme.qml"
    archive="$tmp/prebuilt.tar.gz"
    tar -C "$tmp/archive" -czf "$archive" bin lib quickshell
    listing="$tmp/listing.txt"
    tar -tzf "$archive" > "$listing"
    # A regular file where the QML module's parent directory should be makes the third
    # swap fail after the CLI and data entries have already been replaced.
    printf 'not-a-directory\n' > "$home/.local/lib/qt6"

    install_prebuilt_archive "$archive" "$listing" "$home"
    status=$?

    assert_status 1 "$status" "a failed prebuilt install should be reported"
    assert_eq "old-cli" "$(cat "$home/.local/bin/caelestia")" \
        "rolling back must restore the previous CLI entry"
    assert_eq "old-tool" "$(cat "$home/.local/bin/myTool")" \
        "rolling back must keep unrelated CLI entries"
    assert_eq "old-data" "$(cat "$home/.local/lib/caelestia/version")" \
        "rolling back must restore the previous data tree"
    assert_eq "old-config" "$(cat "$home/.config/quickshell/caelestia/shell.qml")" \
        "the shell config that was not reached yet must be untouched"
    rm -rf "$tmp"
}

test_prebuilt_install_preserves_files_caelestia_does_not_own() {
    local tmp status archive listing
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home/.local/bin" "$tmp/home/.local/lib/caelestia" \
        "$tmp/home/.local/lib/other" "$tmp/home/.local/lib/qt6/qml/Other" \
        "$tmp/home/.config/quickshell/caelestia" \
        "$tmp/home/.config/quickshell/otherShell" "$tmp/archive/bin" \
        "$tmp/archive/lib/caelestia" "$tmp/archive/lib/qt6/qml/Caelestia" \
        "$tmp/archive/lib/qt6/qml/M3Shapes" "$tmp/archive/quickshell/caelestia"
    printf 'old-cli\n' > "$tmp/home/.local/bin/caelestia"
    printf 'tool\n' > "$tmp/home/.local/bin/myTool"
    printf 'old-data\n' > "$tmp/home/.local/lib/caelestia/version"
    printf 'other-lib\n' > "$tmp/home/.local/lib/other/libother.so"
    printf 'other-qml\n' > "$tmp/home/.local/lib/qt6/qml/Other/qmldir"
    printf 'old-config\n' > "$tmp/home/.config/quickshell/caelestia/shell.qml"
    printf 'other-shell\n' > "$tmp/home/.config/quickshell/otherShell/shell.qml"
    printf 'new-cli\n' > "$tmp/archive/bin/caelestia"
    printf 'new-data\n' > "$tmp/archive/lib/caelestia/version"
    printf 'new-qml\n' > "$tmp/archive/lib/qt6/qml/Caelestia/qmldir"
    printf 'new-shapes\n' > "$tmp/archive/lib/qt6/qml/M3Shapes/qmldir"
    printf 'new-config\n' > "$tmp/archive/quickshell/caelestia/theme.qml"
    archive="$tmp/prebuilt.tar.gz"
    tar -C "$tmp/archive" -czf "$archive" bin lib quickshell
    listing="$tmp/listing.txt"
    tar -tzf "$archive" > "$listing"

    install_prebuilt_archive "$archive" "$listing" "$tmp/home"
    status=$?

    assert_status 0 "$status" "a complete prebuilt extract should install"
    assert_eq "new-cli" "$(cat "$tmp/home/.local/bin/caelestia")" "the shipped CLI entry should be replaced"
    assert_eq "tool" "$(cat "$tmp/home/.local/bin/myTool")" "an unrelated CLI entry must survive"
    assert_eq "other-lib" "$(cat "$tmp/home/.local/lib/other/libother.so")" \
        "an unrelated library must survive"
    assert_eq "other-qml" "$(cat "$tmp/home/.local/lib/qt6/qml/Other/qmldir")" \
        "an unrelated QML module must survive"
    assert_eq "new-qml" "$(cat "$tmp/home/.local/lib/qt6/qml/Caelestia/qmldir")" \
        "the Caelestia QML module should be replaced"
    assert_eq "new-shapes" "$(cat "$tmp/home/.local/lib/qt6/qml/M3Shapes/qmldir")" \
        "the M3Shapes QML module should be installed"
    assert_eq "other-shell" "$(cat "$tmp/home/.config/quickshell/otherShell/shell.qml")" \
        "another quickshell config must survive"
    assert_eq "new-config" "$(cat "$tmp/home/.config/quickshell/caelestia/theme.qml")" \
        "the Caelestia shell config should be replaced"
    assert_file_missing "$tmp/home/.config/quickshell/caelestia/shell.qml" \
        "a file absent from the new shell config must not survive"
    rm -rf "$tmp"
}

test_install_prebuilt_archive_replaces_all_trees_and_keeps_state() {
    local tmp status archive listing
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/home/.local/bin" "$tmp/home/.local/lib/caelestia" \
        "$tmp/home/.config/quickshell/caelestia" "$tmp/archive/bin" \
        "$tmp/archive/lib/caelestia" "$tmp/archive/quickshell/caelestia"
    printf 'old-cli\n' > "$tmp/home/.local/bin/caelestia"
    printf 'old-data\n' > "$tmp/home/.local/lib/caelestia/version"
    printf 'old-config\n' > "$tmp/home/.config/quickshell/caelestia/shell.qml"
    printf 'old-setting\n' > "$tmp/home/.config/quickshell/caelestia/shell.json"
    printf 'new-setting\n' > "$tmp/archive/quickshell/caelestia/shell.json"
    printf 'new-cli\n' > "$tmp/archive/bin/caelestia"
    printf 'new-data\n' > "$tmp/archive/lib/caelestia/version"
    printf 'new-config\n' > "$tmp/archive/quickshell/caelestia/theme.qml"
    archive="$tmp/prebuilt.tar.gz"
    tar -C "$tmp/archive" -czf "$archive" bin lib quickshell
    listing="$tmp/listing.txt"
    tar -tzf "$archive" > "$listing"

    install_prebuilt_archive "$archive" "$listing" "$tmp/home" "$tmp/archive-helper"
    status=$?

    assert_status 0 "$status" "a complete prebuilt extract should install"
    assert_eq "new-cli" "$(cat "$tmp/home/.local/bin/caelestia")" "the new CLI should be installed"
    assert_eq "new-data" "$(cat "$tmp/home/.local/lib/caelestia/version")" "the new data should be installed"
    assert_eq "new-config" "$(cat "$tmp/home/.config/quickshell/caelestia/theme.qml")" \
        "the new config tree should be installed"
    assert_file_missing "$tmp/home/.config/quickshell/caelestia/shell.qml" \
        "a file absent from the new archive must not survive the replacement"
    assert_eq "new-setting" "$(cat "$tmp/home/.config/quickshell/caelestia/shell.json")" \
        "the release's shell settings must replace the old tree"
    rm -rf "$tmp"
}

test_privileged_copy_file_copies_the_source_with_the_requested_mode() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/dest"
    printf 'font\n' > "$tmp/source.ttf"
    chmod 0777 "$tmp/source.ttf"

    privileged_copy_file "$tmp/source.ttf" "$tmp/dest/source.ttf" 0644
    status=$?

    assert_status 0 "$status" "a regular file should be copied"
    assert_eq "font" "$(cat "$tmp/dest/source.ttf")" "with the source's contents"
    assert_eq "644" "$(stat -c %a "$tmp/dest/source.ttf")" "and the mode the caller asked for"
}

test_privileged_copy_file_refuses_a_symlinked_source() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/dest"
    printf 'elsewhere\n' > "$tmp/real.ttf"
    ln -s "$tmp/real.ttf" "$tmp/link.ttf"

    privileged_copy_file "$tmp/link.ttf" "$tmp/dest/link.ttf" 0644 2>/dev/null
    status=$?

    assert_status 1 "$status" "a source that is a link must not be opened"
    assert_file_missing "$tmp/dest/link.ttf" "and so nothing is put in its place"
}

test_privileged_copy_tree_keeps_the_layout_and_the_modes() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/
    status=$?

    assert_status 0 "$status" "a tree of plain files should be promoted"
    assert_file_exists "$tmp/dest/usr/share/app/data.txt"
    assert_eq "$(stat -c %a "$tmp/stage/usr/share/app/run")" "$(stat -c %a "$tmp/dest/usr/share/app/run")" \
        "the executable should keep its mode"
    assert_eq "$(stat -c %a "$tmp/stage/usr/share/app/data.txt")" "$(stat -c %a "$tmp/dest/usr/share/app/data.txt")" \
        "and a data file should keep its own"
}

test_privileged_copy_tree_refuses_a_link_out_of_the_tree() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"
    ln -s /etc/passwd "$tmp/stage/usr/share/app/escape"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/ 2>/dev/null
    status=$?

    assert_status 1 "$status" "a link that leaves the tree must be refused"
    assert_file_missing "$tmp/dest/usr/share/app/run" "and nothing at all may be copied across"
}

test_privileged_copy_tree_recreates_a_link_inside_its_own_directory() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"
    ln -s run "$tmp/stage/usr/share/app/run-alias"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/
    status=$?

    assert_status 0 "$status" "a command alias is part of what the build installed"
    [[ -L "$tmp/dest/usr/share/app/run-alias" ]] || fail "the alias should be promoted as a link"
    assert_eq "run" "$(readlink "$tmp/dest/usr/share/app/run-alias")" "pointing at the file beside it"
}

test_privileged_copy_tree_refuses_a_link_to_a_system_binary() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/usr/bin" "$tmp/dest"
    ln -s bash "$tmp/stage/usr/bin/gsr-kms-server"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/bin/gsr-kms-server 2>/dev/null
    status=$?

    assert_status 1 "$status" "a link whose target is not part of the staged tree must be refused"
    assert_file_missing "$tmp/dest/usr/bin/gsr-kms-server"
}

test_privileged_copy_tree_refuses_a_stage_that_holds_nothing() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/usr/share" "$tmp/dest"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/
    status=$?

    assert_status 1 "$status" "an install that staged no file must not report success"
}

test_privileged_copy_tree_refuses_a_setuid_file() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"
    chmod 4755 "$tmp/stage/usr/share/app/run"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/ 2>/dev/null
    status=$?

    assert_status 1 "$status" "a setuid file a user built must not arrive as root's"
    assert_file_missing "$tmp/dest/usr/share/app/run"
}

test_privileged_copy_tree_refuses_group_or_other_writable_files_and_directories() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"
    chmod 0666 "$tmp/stage/usr/share/app/data.txt"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/ 2>/dev/null
    status=$?
    assert_status 1 "$status" "a world-writable file must not be installed as root"

    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"
    chmod 0777 "$tmp/stage/usr/share/app"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/ 2>/dev/null
    status=$?
    assert_status 1 "$status" "a world-writable directory must not be installed as root"
}

test_privileged_copy_tree_requires_an_exact_binary_path_in_the_allowlist() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/usr/bin" "$tmp/dest"
    printf '#!/bin/sh\n' > "$tmp/stage/usr/bin/tool"
    chmod 0755 "$tmp/stage/usr/bin/tool"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" 2>/dev/null
    status=$?
    assert_status 1 "$status" "an install without an explicit allowlist must be refused"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/bin/tool
    status=$?
    assert_status 0 "$status" "an explicit exact path should be accepted"

    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/usr/bin" "$tmp/dest"
    printf '#!/bin/sh\n' > "$tmp/stage/usr/bin/sudo"
    chmod 0755 "$tmp/stage/usr/bin/sudo"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/bin/sudo 2>/dev/null
    status=$?
    assert_status 1 "$status" "critical system binaries must remain refused even when named"
    assert_file_missing "$tmp/dest/usr/bin/sudo"
}

test_path_policy_allows_prefix_entries_but_never_replaces_binaries() {
    # The policy the root-side copy applies is the same path_matches_allowlist the host
    # checks against, so it is exercised directly rather than by slicing the heredoc.
    path_matches_allowlist usr/share/locale/fr/LC_MESSAGES/kcmcorners.mo 1 usr/share/locale/
    assert_status 0 "$?" "a prefix allowlist entry must permit replacing its own files on reinstall"

    path_matches_allowlist usr/bin/tool 1 usr/bin/
    assert_status 1 "$?" "binaries stay refused on a prefix allowlist even when root-owned"

    path_matches_allowlist usr/share/app/file.conf 1 usr/share/app/file.conf
    assert_status 0 "$?" "an exact allowlist entry stays accepted"

    path_matches_allowlist usr/share/app/other.conf 1 usr/share/app/file.conf
    assert_status 1 "$?" "an exact allowlist entry does not cover a sibling file"

    path_matches_allowlist etc/pam.d/login 1 etc/pam.d/
    assert_status 1 "$?" "a sensitive path stays refused even inside a prefix allowlist"
}

test_overwriting_an_existing_root_owned_file_honours_prefix_allowlists() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/usr/share/app" "$tmp/dest/usr/share/app"
    printf 'new\n' > "$tmp/stage/usr/share/app/file.conf"
    printf 'old\n' > "$tmp/dest/usr/share/app/file.conf"
    # The destination tree must be owned by the invoking user for the copy to proceed
    # here; the root-owned path is covered by path_matches_allowlist above.
    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix usr/share/app/
    status=$?

    assert_status 0 "$status" "a prefix allowlist entry must permit replacing its own file"
    assert_eq "new" "$(cat "$tmp/dest/usr/share/app/file.conf")" \
        "the replaced file should hold the new content"
}

test_privileged_copy_tree_refuses_a_stage_that_reaches_outside_the_install_prefixes() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/etc/sudoers.d" "$tmp/dest"
    printf 'ALL ALL=(ALL) NOPASSWD:ALL\n' > "$tmp/stage/etc/sudoers.d/evil"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" prefix etc/sudoers.d/evil 2>/dev/null
    status=$?

    assert_status 1 "$status" "a staged sudoers rule must be refused"
    assert_file_missing "$tmp/dest/etc/sudoers.d/evil"
}

test_contained_layout_requires_a_safe_destination() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage/components" "$tmp/dest"
    printf 'import QtQuick\n' > "$tmp/stage/Main.qml"
    printf 'theme.conf\n' > "$tmp/stage/theme.conf"
    printf 'card\n' > "$tmp/stage/components/Card.qml"

    contained_destination_is_safe /usr/share/sddm/themes/caelestia
    status=$?
    assert_status 0 "$status" "the SDDM theme destination is a safe contained target"

    contained_destination_is_safe "$tmp/dest"
    status=$?
    assert_status 1 "$status" "an arbitrary contained destination must be refused"

    contained_destination_is_safe /usr/share/sddm/themes/../etc
    status=$?
    assert_status 1 "$status" "a contained destination traversal must be refused"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" contained 2>/dev/null
    status=$?
    assert_status 1 "$status" "the contained copy helper must enforce the safe destination"
    assert_file_missing "$tmp/dest/Main.qml"
}

test_privileged_copy_tree_refuses_a_contained_layout_by_default() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/stage" "$tmp/dest"
    printf 'import QtQuick\n' > "$tmp/stage/Main.qml"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" 2>/dev/null
    status=$?

    assert_status 1 "$status" "a staged build still may not write a bare file name"
    assert_file_missing "$tmp/dest/Main.qml"
}

test_staged_path_is_installable_requires_an_explicit_allowlist() {
    local path status
    for path in usr/lib/libapp.so usr/lib64/libapp.so \
        usr/share/applications/app.desktop usr/share/icons/hicolor/index.theme \
        etc/xdg/app.conf etc/fonts/conf.d/50-app.conf share/plasma/shells/x; do
        staged_path_is_installable "$path"
        status=$?
        assert_status 1 "$status" "the default path policy must refuse $path without an allowlist"
    done
}

test_staged_path_is_installable_refuses_what_root_would_run() {
    local path status
    for path in etc/sudoers.d/evil etc/passwd etc/shadow usr/lib/systemd/system/evil.service \
        usr/lib64/systemd/system/evil.service usr/share/dbus-1/system.d/evil.conf \
        usr/share/dbus-1/system-services/evil.service usr/lib/tmpfiles.d/evil.conf \
        usr/lib64/tmpfiles.d/evil.conf usr/lib/sysctl.d/evil.conf usr/bin/../../etc/passwd \
        usr/bin/app usr/bin/sudo usr/local/bin/app bin/app sbin/app \
        lib/systemd/system/evil.service lib64/systemd/system/evil.service \
        usr/local/lib/systemd/system/evil.service usr/lib/udev/rules.d/evil.rules \
        usr/share/polkit-1/rules.d/evil.rules usr/lib/security/evil.so \
        etc/xdg/autostart/evil.desktop \
        /etc/sudoers.d/evil etc/xdg/../../etc/passwd; do
        staged_path_is_installable "$path"
        status=$?
        assert_status 1 "$status" "root must not install $path out of a tree this user wrote"
    done
}

test_install_staged_tree_installs_what_the_build_wrote_under_destdir() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/dest" "$tmp/src"
    printf 'built\n' > "$tmp/src/payload"

    install_staged_tree "$tmp/dest" --allow usr/share/app/payload -- sh -c 'mkdir -p "$DESTDIR/usr/share/app" && cp "$1" "$DESTDIR/usr/share/app/payload"' _ "$tmp/src/payload"
    status=$?

    assert_status 0 "$status" "the staged install should succeed"
    assert_file_exists "$tmp/dest/usr/share/app/payload" "and put the build's file under the destination"
}

test_install_staged_tree_reports_a_failed_install() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/dest"

    install_staged_tree "$tmp/dest" --allow usr/share/app/payload -- sh -c 'exit 3'
    status=$?

    assert_status 1 "$status" "a failed install must be reported to the caller"
}

test_privileged_copy_tree_requires_an_explicit_allowlist() {
    local tmp status
    tmp="$(new_tmpdir)"
    make_stage_fixture "$tmp"

    privileged_copy_tree "$tmp/stage" "$tmp/dest" 2>/dev/null
    status=$?

    assert_status 1 "$status" "a prefix copy without --allow must be refused"
    assert_file_missing "$tmp/dest/usr/share/app/run"
}

test_privileged_copy_file_refuses_a_symlinked_parent() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/realdir" "$tmp/dest"
    printf 'font\n' > "$tmp/realdir/source.ttf"
    ln -s "$tmp/realdir" "$tmp/linkdir"

    privileged_copy_file "$tmp/linkdir/source.ttf" "$tmp/dest/source.ttf" 0644 2>/dev/null
    status=$?

    assert_status 1 "$status" "a source reached through a symlinked parent must be refused"
    assert_file_missing "$tmp/dest/source.ttf"
}

test_privileged_helper_script_stays_inside_the_bundle() {
    local tmp script
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/scripts/lib"
    : > "$tmp/scripts/lib/privileged-remove-path.sh"
    script="$(BUNDLE_DIR="$tmp" privileged_helper_script)"
    assert_eq "$tmp/scripts/lib/privileged-remove-path.sh" "$script" \
        "the root helper must be resolved from the trusted bundle, not PATH"
}

test_caelestia_run_root_helper_uses_the_mediated_step_wrapper() {
    local tmp log status
    tmp="$(new_tmpdir)"
    log="$tmp/mediated.log"
    mkdir -p "$tmp/scripts/lib" "$tmp/bin"
    : > "$tmp/scripts/lib/privileged-remove-path.sh"
    stub_bin "$tmp/bin" step "
printf 'argv=%s\n' \"\$*\" >> '$log'
printf 'fd9=%s\n' \"\$(cat <&9)\" >> '$log'
exit 0"
    stub_bin "$tmp/bin" sudo 'exit 0'

    (
        BUNDLE_DIR="$tmp"
        CAELESTIA_SUDO_MEDIATED=1
        CAELESTIA_SUDO_SHIM="$tmp/bin/sudo"
        CAELESTIA_SUDO_ENTRY_TOKEN=entry-token
        caelestia_run_root_helper remove /etc/example 0
    )
    status=$?

    assert_status 0 "$status" "a mediated helper call should succeed"
    assert_contains "$(cat "$log")" \
        "argv=$tmp/scripts/lib/privileged-remove-path.sh --mode remove -- /etc/example" \
        "the helper script must be handed to the trusted chain with its mode and path"
    assert_contains "$(cat "$log")" "fd9=entry-token" \
        "the mediated entry token must reach the trusted chain"
}

test_caelestia_run_root_helper_maps_modes_to_the_helper_argv() {
    local tmp log status
    tmp="$(new_tmpdir)"
    log="$tmp/mediated.log"
    mkdir -p "$tmp/scripts/lib" "$tmp/bin"
    : > "$tmp/scripts/lib/privileged-remove-path.sh"
    stub_bin "$tmp/bin" step "printf '%s\n' \"\$*\" >> '$log'"
    stub_bin "$tmp/bin" sudo 'exit 0'

    (
        BUNDLE_DIR="$tmp"
        CAELESTIA_SUDO_MEDIATED=1
        CAELESTIA_SUDO_SHIM="$tmp/bin/sudo"
        CAELESTIA_SUDO_ENTRY_TOKEN=entry-token
        caelestia_run_root_helper remove /usr/share/fonts/caelestia 1
    )
    status=$?
    assert_status 0 "$status" "the recursive remove should succeed"
    assert_contains "$(cat "$log")" \
        "--mode remove --recursive -- /usr/share/fonts/caelestia" \
        "a recursive remove keeps its mode and path"

    : > "$log"
    (
        BUNDLE_DIR="$tmp"
        CAELESTIA_SUDO_MEDIATED=1
        CAELESTIA_SUDO_SHIM="$tmp/bin/sudo"
        CAELESTIA_SUDO_ENTRY_TOKEN=entry-token
        caelestia_run_root_helper contains need /etc/ssh/sshd_config
    )
    status=$?
    assert_status 0 "$status" "a content check should succeed"
    assert_contains "$(cat "$log")" \
        "--mode contains --needle need -- /etc/ssh/sshd_config" \
        "the content check carries the needle and its path"

    : > "$log"
    (
        BUNDLE_DIR="$tmp"
        CAELESTIA_SUDO_MEDIATED=1
        CAELESTIA_SUDO_SHIM="$tmp/bin/sudo"
        CAELESTIA_SUDO_ENTRY_TOKEN=entry-token
        caelestia_run_root_helper edit-ccache /etc/makepkg.conf
    )
    status=$?
    assert_status 0 "$status" "the ccache edit should succeed"
    assert_contains "$(cat "$log")" \
        "--mode edit-ccache -- /etc/makepkg.conf" \
        "the ccache edit names its mode and file"

    : > "$log"
    (
        BUNDLE_DIR="$tmp"
        CAELESTIA_SUDO_MEDIATED=1
        CAELESTIA_SUDO_SHIM="$tmp/bin/sudo"
        CAELESTIA_SUDO_ENTRY_TOKEN=entry-token
        caelestia_run_root_helper rmdir-if-empty /etc/keyd
    )
    status=$?
    assert_status 0 "$status" "removing an empty directory should succeed"
    assert_contains "$(cat "$log")" \
        "--mode rmdir-if-empty -- /etc/keyd" \
        "the empty-directory mode names its path"
}

test_shell_process_matches_only_an_exact_quickshell_config_argument() {
    local tmp config status
    tmp="$(new_tmpdir)"
    config="$tmp/missing-config.qml"
    shell_process_argv_matches_config "$config" 0 quickshell -n -p "$config"
    status=$?
    assert_status 0 "$status" "quickshell -p <exact path> should match"
    shell_process_argv_matches_config "$config" 0 /usr/bin/quickshell --path="$config"
    status=$?
    assert_status 0 "$status" "the long --path form should match"
    shell_process_argv_matches_config "$config" 0 quickshell -n -p "$config.bak"
    status=$?
    assert_status 1 "$status" "a longer path with the target as a prefix must not match"
    shell_process_argv_matches_config "$config" 0 bash -c "quickshell -p $config"
    status=$?
    assert_status 1 "$status" "a shell command line mentioning the config must not match"
}

test_shell_process_matches_config_directories_and_names() {
    local tmp config config_dir status
    tmp="$(new_tmpdir)"
    config="$tmp/.config/quickshell/caelestia/shell.qml"
    config_dir="${config%/*}"

    shell_process_argv_matches_config "$config" 0 quickshell -p "$config_dir"
    status=$?
    assert_status 0 "$status" "quickshell -p <config directory> should match"
    shell_process_argv_matches_config "$config" 0 quickshell --path="$config_dir/"
    status=$?
    assert_status 0 "$status" "the long --path form with a trailing slash should match"
    shell_process_argv_matches_config "$config" 0 quickshell -c caelestia
    status=$?
    assert_status 0 "$status" "quickshell -c <config name> should match"
    shell_process_argv_matches_config "$config" 0 quickshell --config=caelestia
    status=$?
    assert_status 0 "$status" "the long --config form should match"
    shell_process_argv_matches_config "$config" 0 quickshell -ccaelestia
    status=$?
    assert_status 0 "$status" "the attached -c form should match"
    shell_process_argv_matches_config "$config" 0 quickshell -c other
    status=$?
    assert_status 1 "$status" "a different config name must not match"
    shell_process_argv_matches_config "$config" 0 quickshell -p "$config_dir-other"
    status=$?
    assert_status 1 "$status" "a sibling directory must not match"
}

test_process_file_matching_reads_exact_cmdline_arguments() {
    local tmp config status
    tmp="$(new_tmpdir)"
    config="$tmp/cfg/shell.qml"
    mkdir -p "$tmp/proc/4242" "$tmp/proc/4243" "$tmp/cfg"
    : > "$config"
    printf '%s\0' quickshell -n -p "$config.bak" > "$tmp/proc/4242/cmdline"
    printf '%s\0' quickshell -n -p "$config" > "$tmp/proc/4243/cmdline"
    CAELESTIA_PROC_ROOT="$tmp/proc" shell_process_matches_config 4242 "$config"
    status=$?
    assert_status 1 "$status" "the decoy process should not match"
    CAELESTIA_PROC_ROOT="$tmp/proc" shell_process_pids "$config" > "$tmp/pids"
    assert_eq "4243" "$(cat "$tmp/pids")" "only the exact process should be reported"
}

test_privileged_write_file_writes_content_without_a_source_path() {
    local tmp status
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/dest"

    privileged_write_file "$tmp/dest/file.conf" 0644 "$(printf 'a\nb')"
    status=$?

    assert_status 0 "$status" "a generated file should be written"
    assert_eq "$(printf 'a\nb')" "$(cat "$tmp/dest/file.conf")" "with the supplied content"
    assert_eq "644" "$(stat -c %a "$tmp/dest/file.conf")" "and the requested mode"
}

test_privileged_remove_helper_refuses_what_is_outside_its_allowlist() {
    local helper tmp
    helper="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/privileged-remove-path.sh"
    tmp="$(new_tmpdir)"

    bash "$helper" --mode remove -- /var/tmp/owned 2>/dev/null
    assert_status 1 "$?" "a path outside every allowed prefix must be refused"

    bash "$helper" --mode remove -- /etc/passwd 2>/dev/null
    assert_status 1 "$?" "an allowlist wildcard must not reach a system account file"

    bash "$helper" --mode remove -- /etc/shadow 2>/dev/null
    assert_status 1 "$?" "an allowlist wildcard must not reach the shadow file"

    bash "$helper" --mode remove -- /usr/bin/sudo 2>/dev/null
    assert_status 1 "$?" "an allowlist wildcard must not reach a system binary"

    bash "$helper" --mode remove -- /etc/../etc/passwd 2>/dev/null
    assert_status 1 "$?" "a traversal path must be refused"

    bash "$helper" --mode bogus -- /etc/keyd/quickshell.conf 2>/dev/null
    assert_status 1 "$?" "an unknown mode must be refused"

    bash "$helper" --mode remove -- 2>/dev/null
    assert_status 1 "$?" "a missing path must be refused"

    bash "$helper" --mode edit-ccache -- /etc/keyd/quickshell.conf 2>/dev/null
    assert_status 1 "$?" "an edit is only allowed for the one file it edits"

    rm -rf "$tmp"
}

# A path the uninstaller names must be accepted by the helper -- the allowlist and the
# call sites are one contract. This runs the helper's own check without touching the host.
test_privileged_remove_helper_accepts_the_paths_the_uninstaller_names() {
    local helper path
    helper="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/privileged-remove-path.sh"

    for path in \
        /usr/share/fonts/caelestia \
        /usr/lib/caelestia \
        /etc/pam.d/kde-face \
        /etc/udev/rules.d/70-uinput.rules; do
        # The path need not exist, but its parents have to: a missing allowlisted path is
        # a no-op success, and the helper only walks real parent directories.
        bash "$helper" --mode remove -- "$path" 2>/dev/null
        assert_status 0 "$?" "the helper must accept the uninstaller's path: $path"
    done
}

test_privileged_remove_helper_handles_symlinks_inside_the_allowlist() {
    local helper
    helper="$(cat "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/privileged-remove-path.sh")"

    assert_contains "$helper" '[[ -f "$path" || -L "$path" ]]' \
        "a symlink the uninstaller lists must be removable itself"
    assert_contains "$helper" 'realpath -e -- "$parent"' \
        "system symlinked parents such as /usr/lib64 must resolve before the allowlist recheck"
    assert_not_contains "$helper" '[[ -L "$prefix" ]] && return 1' \
        "a distribution symlinked parent must not be rejected outright"
}

run_tests
