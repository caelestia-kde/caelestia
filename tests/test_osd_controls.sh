#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OSD="$REPO_ROOT/shell/modules/osd"

test_the_osd_controls_are_built_in() {
    local file
    for file in Content.qml OutputSelector.qml MicControls.qml BrightnessControls.qml; do
        assert_file_exists "$OSD/$file"
    done

    local content
    content="$(cat "$OSD/Content.qml")"

    assert_contains "$content" "OutputSelector {" "the volume capsule should own the built-in output selector"
    assert_contains "$content" "MicControls {" "the microphone controls should be built in"
    assert_contains "$content" "BrightnessControls {" "the brightness controls should be built in"
    assert_contains "$content" "readonly property bool popupOpen" "a menu in the OSD needs a shared open state"

    local plugin_refs
    plugin_refs="$(grep -rn 'caelestia-osd-controls' "$OSD" --include='*.qml' || true)"
    assert_eq "" "$plugin_refs" "the OSD must not load its controls from a plugin folder"
}

test_the_osd_stays_open_while_a_menu_is_open() {
    local wrapper interactions window
    wrapper="$(cat "$OSD/Wrapper.qml")"
    interactions="$(cat "$REPO_ROOT/shell/modules/drawers/Interactions.qml")"
    window="$(cat "$REPO_ROOT/shell/modules/drawers/ContentWindow.qml")"

    assert_contains "$wrapper" 'readonly property bool contentPopupOpen' \
        "the OSD wrapper needs the menu state from its content"
    assert_contains "$wrapper" 'if (!root.hovered && !root.contentPopupOpen)' \
        "the hide timer must not close the OSD behind an open menu"
    assert_contains "$interactions" 'panels.osd.contentPopupOpen' \
        "pointer tracking must keep the OSD alive while a menu is open"
    assert_contains "$window" '(panels.osd.contentPopupOpen ?? false)' \
        "the content window must capture input for a menu that extends past the OSD"
}

test_the_osd_capsules_use_the_shared_slider() {
    local slider
    slider="$(cat "$REPO_ROOT/shell/components/controls/FilledSlider.qml")"

    assert_contains "$slider" 'property color trackColour' \
        "the OSD capsule should be able to own the slider background"
    assert_contains "$slider" 'property real bottomRadius' \
        "the slider should follow the capsule's junction radius"
    assert_contains "$slider" 'animate: !moving' \
        "the handle icon should animate between states but not during a drag"
}

test_the_new_osd_components_are_localized() {
    local file
    for file in OutputSelector.qml MicControls.qml BrightnessControls.qml; do
        assert_not_contains "$(cat "$OSD/$file")" 'i18n.js' \
            "$file should use the shell translation catalogue"
        assert_contains "$(cat "$OSD/$file")" 'qsTr(' \
            "$file should localize its user-visible strings"
    done
}

run_tests
