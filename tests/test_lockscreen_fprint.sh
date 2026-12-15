#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCKSCREEN="$REPO_ROOT/src/kde/shells/caelestia.desktop/contents/lockscreen"
PILL="$LOCKSCREEN/components/PasswordPill.qml"
UI="$LOCKSCREEN/LockScreenUi.qml"

test_the_lock_screen_reads_the_fingerprint_bridge_state() {
    local pill
    pill="$(cat "$PILL")"

    assert_contains "$pill" 'caelestia/fprint-state' \
        "the pill should read the bridge's state file"
    assert_contains "$pill" 'XDG_CACHE_HOME:-$HOME/.cache' \
        "the cache path must follow the user's cache directory, not a fixed home path"
    assert_contains "$pill" 'function showSuccess()' \
        "a read match should morph the pill into a success check"
    assert_contains "$pill" 'function showFingerprint()' \
        "a failed read should morph back to the sensor button"
}

test_the_lock_screen_publishes_its_fingerprint_availability() {
    local ui
    ui="$(cat "$UI")"

    assert_contains "$ui" 'caelestia/fprint-available' \
        "the lock screen should read the sensor availability probe"
    assert_contains "$ui" 'property bool fprintSensorAvailable: true' \
        "the sensor view should be the unknown state, so a negative probe reveals the field"
    assert_contains "$ui" 'onFingerprintAttemptFailed' \
        "a failed fingerprint attempt should reach the pill"
}

test_the_lock_screen_has_no_machine_specific_paths() {
    local hits
    hits="$(grep -rn '/home/deveber' "$LOCKSCREEN" --include='*.qml' || true)"
    assert_eq "" "$hits" "the lockscreen must not carry a fixed home directory"
}

test_the_segmented_pill_shape_is_part_of_the_package() {
    assert_file_exists "$LOCKSCREEN/components/SegmentShape.qml"
    assert_contains "$(cat "$PILL")" 'SegmentShape {' \
        "the segmented input should draw with the shared shape"
}

run_tests
