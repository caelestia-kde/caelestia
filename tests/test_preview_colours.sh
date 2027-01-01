#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COLOURS="$REPO_ROOT/shell/services/Colours.qml"
PREVIEW_COLOURS="$REPO_ROOT/shell/services/PreviewColours.qml"
PREVIEW_PALETTES="$REPO_ROOT/shell/services/PreviewPalettes.qml"
WALLPAPERS="$REPO_ROOT/shell/services/Wallpapers.qml"
WALLPAPER_QML="$REPO_ROOT/shell/modules/background/Wallpaper.qml"
LAUNCHER="$REPO_ROOT/shell/modules/launcher/Content.qml"
APPLIST="$REPO_ROOT/shell/modules/launcher/AppList.qml"
M3VARIANTS="$REPO_ROOT/shell/modules/launcher/services/M3Variants.qml"

COLOURS_SRC="$(cat "$COLOURS")"
PC_SRC="$(cat "$PREVIEW_COLOURS")"
WALL_SRC="$(cat "$WALLPAPERS")"
LAUNCHER_SRC="$(cat "$LAUNCHER")"

# How many times a file writes the preview palette on or off, so that "one owner" is measurable.
writes_to_the_preview_scheme() {
    local on off
    on="$(grep -c 'Colours\.showPreview = true' "$1" || true)"
    off="$(grep -c 'Colours\.showPreview = false' "$1" || true)"
    printf '%s' "$((on + off))"
}

test_the_preview_state_lives_in_one_component() {
    assert_contains "$PC_SRC" 'function show(source: string): void' "show must be part of the interface"
    assert_contains "$PC_SRC" 'function hold(): void' "hold must be part of the interface"
    assert_contains "$PC_SRC" 'function release(): void' "release must be part of the interface"
    assert_contains "$PC_SRC" 'function stop(): void' "stop must be part of the interface"
    assert_not_contains "$WALL_SRC" 'previewColourLock' "a latch on the preview must stay inside the component"
    assert_not_contains "$WALL_SRC" 'pendingPreviewClear' "a deferred clear must stay inside the component"
    assert_not_contains "$WALL_SRC" 'getPreviewColoursProc' "the matugen process must be owned by the component"
}

test_only_colours_shows_the_preview_scheme() {
    assert_eq "1" "$(grep -c 'root.showPreview = true' "$COLOURS" || true)" \
        "exactly one place may turn the preview scheme on"
    assert_contains "$COLOURS_SRC" 'function loadPreview(data: string): void' \
        "a process result must go through it"
    assert_eq "0" "$(writes_to_the_preview_scheme "$PREVIEW_COLOURS")" \
        "the component must not write the preview scheme"
    assert_eq "0" "$(writes_to_the_preview_scheme "$M3VARIANTS")" \
        "the variant picker must not write the preview scheme"
    assert_eq "0" "$(writes_to_the_preview_scheme "$APPLIST")" \
        "the scheme picker must not write the preview scheme"
    assert_eq "0" "$(writes_to_the_preview_scheme "$WALLPAPERS")" \
        "Wallpapers must not write the preview scheme"
}

test_the_picker_carries_no_second_preview_flag() {
    assert_not_contains "$WALL_SRC" 'property bool showPreview' \
        "the picker's preview state must be derived, not a flag beside Colours.showPreview"
    assert_contains "$WALL_SRC" 'readonly property bool previewing' \
        "and it is derived from the path being previewed"
}

test_a_result_is_shown_only_when_it_loaded_and_is_still_wanted() {
    assert_contains "$PC_SRC" 'if (!root.active && !root.held)' "a result nobody waits for must be dropped"
    assert_contains "$PC_SRC" 'root.wanted !== root.running' "a result for an earlier highlight must not be shown"
    assert_contains "$PC_SRC" 'Colours.loadPreview(text)' "the result must go through the scheme parse gate"
}

test_a_known_palette_is_shown_without_rendering_it_again() {
    check_qml_function "a palette worked out before is shown at once, and only a missing one is rendered" \
        "$PREVIEW_COLOURS" show '
let known = true, renders = 0;
globalThis.root = { showKnown: () => known };
globalThis.proc = { running: false };
globalThis.start = () => renders++;
show("/a.png");
assert.strictEqual(renders, 0);
known = false;
show("/b.png");
assert.strictEqual(renders, 1);'
    check_qml_function "only a palette that is known reaches the screen" "$PREVIEW_COLOURS" showKnown '
const shown = [];
globalThis.PreviewPalettes = { get: source => source === "/a.png" ? "palette a" : "" };
globalThis.Colours = { loadPreview: text => shown.push(text) };
globalThis.wanted = "/a.png";
assert.strictEqual(showKnown(), true);
globalThis.wanted = "/b.png";
assert.strictEqual(showKnown(), false);
assert.deepStrictEqual(shown, ["palette a"]);'
}

test_a_palette_is_kept_for_the_settings_it_was_made_with() {
    check_qml_function "another mode is another palette, unless the picture decides it" "$PREVIEW_PALETTES" keyFor '
globalThis.Colours = { smartArg: ["--no-smart"], currentLight: false, variant: "v", flavour: "f", intensity: 1 };
const dark = keyFor("/a.png");
Colours.currentLight = true;
assert.notStrictEqual(keyFor("/a.png"), dark);
Colours.smartArg = [];
const smart = keyFor("/a.png");
Colours.currentLight = false;
assert.strictEqual(keyFor("/a.png"), smart);'
}

test_missing_palettes_are_rendered_ahead_outside_game_mode() {
    check_qml_function "known and failed pictures are skipped, and game mode rests the queue" "$PREVIEW_PALETTES" next '
globalThis.GameMode = { enabled: true };
globalThis.proc = { running: false };
globalThis.root = {
    queue: ["", "/known", "/failed", "/new", "/later"],
    palettes: { "/known": "p" }, failed: { "/failed": true }, keyFor: source => source
};
next();
assert.strictEqual(proc.running, false);
assert.strictEqual(root.queue.length, 5);
GameMode.enabled = false;
next();
assert.strictEqual(proc.running, true);
assert.strictEqual(root.running, "/new");
assert.deepStrictEqual(root.queue, ["/later"]);'
}

test_the_preview_ends_only_while_nothing_wants_it() {
    assert_contains "$PC_SRC" 'if (!active && !held)' "the preview is cleared only while nothing wants it"
}

test_previewing_never_changes_the_desktop_wallpaper() {
    assert_not_contains "$WALL_SRC" 'previousWallpaperEnabledState' \
        "previewing must not toggle the Quickshell wallpaper layer"
    assert_contains "$(cat "$WALLPAPER_QML")" 'property string source: root.screenWallpaper || Wallpapers.actualCurrent' \
        "the desktop wallpaper must follow the applied wallpaper, not the highlighted preview"
}

test_the_applied_scheme_ends_the_hold() {
    assert_contains "$COLOURS_SRC" 'signal schemeApplied' "Colours must announce the scheme in effect"
    assert_contains "$COLOURS_SRC" 'root.schemeApplied()' "and announce it when one is applied"
    assert_contains "$PC_SRC" 'function onSchemeApplied(): void' "the applied scheme landing is what ends the hold"
    assert_contains "$WALL_SRC" 'previewColoursState.hold()' "setting a wallpaper holds the preview"
    assert_contains "$PC_SRC" 'held = Colours.showPreview' "a hold with no preview palette to cover is not armed"
    assert_not_contains "$WALL_SRC" 'previewColoursState.release()' "the hold must not end on the wallpaper path file, which lands before the scheme does"
    assert_not_contains "$LAUNCHER_SRC" 'previewColours' "the launcher must not drive the preview state"
    assert_not_contains "$LAUNCHER_SRC" 'hold()' "the launcher must not hold the preview state"
}

run_tests
