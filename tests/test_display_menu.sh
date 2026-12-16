#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODULE_DIR="$REPO_ROOT/shell/modules/display"
WRAPPER="$MODULE_DIR/Wrapper.qml"
CONTENT="$MODULE_DIR/Content.qml"
MODE_ICON="$MODULE_DIR/ModeIcon.qml"
VISIBILITIES="$REPO_ROOT/shell/services/Visibilities.qml"
DRAWER_VISIBILITIES="$REPO_ROOT/shell/components/DrawerVisibilities.qml"
PANELS="$REPO_ROOT/shell/modules/drawers/Panels.qml"
WINDOW="$REPO_ROOT/shell/modules/drawers/ContentWindow.qml"
INTERACTIONS="$REPO_ROOT/shell/modules/drawers/Interactions.qml"

test_the_menu_slides_up_from_the_bottom_like_the_launcher() {
    local wrapper
    wrapper="$(cat "$WRAPPER")"

    assert_contains "$wrapper" 'required property ShellScreen screen' \
        "the panel belongs to the screen it is shown on"
    assert_contains "$wrapper" 'property real offsetScale: shouldBeActive ? 0 : 1' \
        "the slide follows the open state"
    assert_contains "$wrapper" 'visible: offsetScale < 1' \
        "it is only drawn while sliding or open"
    assert_contains "$wrapper" 'y: parent.height - height + offsetScale * (height + Tokens.spacing.extraLarge)' \
        "it starts below the bottom edge and rises into place"
    assert_contains "$wrapper" 'Behavior on offsetScale' "and the movement is animated"
    assert_contains "$wrapper" 'Loader {' "the menu content is loaded only while needed"
    assert_contains "$wrapper" 'Math.min(400, screen.width - Tokens.padding.large * 2)' \
        "the centre-aligned hero sheet is sized to hold the two small side items"
}

test_the_menu_is_an_infinite_card_carousel_with_icons() {
    local content
    content="$(cat "$CONTENT")"

    assert_contains "$content" 'readonly property var options: Displays.multipleModeOptions()' \
        "the menu uses the shared extend, duplicate and only-display entries"
    assert_contains "$content" 'ListView {' "the cards sit in a horizontal list"
    assert_contains "$content" 'orientation: ListView.Horizontal' \
        "the carousel runs sideways"
    assert_contains "$content" 'highlightRangeMode: ListView.StrictlyEnforceRange' \
        "the selected card is kept in a fixed highlight range"
    assert_contains "$content" 'preferredHighlightBegin: (width - root.largeCardWidth) / 2' \
        "the large selected card is centred"
    assert_contains "$content" 'preferredHighlightEnd: (width + root.largeCardWidth) / 2' \
        "with the small items in the remaining side space"
    assert_contains "$content" 'highlightMoveDuration: Tokens.anim.durations.expressiveFastSpatial' \
        "moving between cards is animated"
    assert_contains "$content" 'readonly property int slotCount: 20000' \
        "the list model holds enough repeating slots to keep cycling"
    assert_contains "$content" 'readonly property int largeCardWidth: 240' \
        "the selected card is the large hero item"
    assert_contains "$content" 'readonly property int smallCardWidth: 56' \
        "the side items use the Material small-item width"
    assert_contains "$content" 'readonly property int cardHeight: 180' \
        "and the whole carousel is more compact than before"
    assert_contains "$content" 'readonly property int cardSpacing: Tokens.spacing.small' \
        "the Material 8dp item spacing"
    assert_contains "$content" 'readonly property int horizontalPadding: Tokens.padding.large' \
        "Material 16dp leading and trailing padding"
    assert_contains "$content" 'readonly property int topPadding: root.horizontalPadding' \
        "the top padding matches the leading and trailing padding"
    assert_contains "$content" 'readonly property int bottomPadding: Tokens.padding.small' \
        "the bottom keeps the 8dp Material padding"
    assert_contains "$content" 'width: slot.selected ? root.largeCardWidth : root.smallCardWidth' \
        "that width follows the selection"
    assert_contains "$content" 'Behavior on width' \
        "and changes with an animation"
    assert_contains "$content" 'height: root.cardHeight' \
        "the selected and inactive cards share one height"
    assert_not_contains "$content" 'scale: slot.selected' \
        "the small items must not be shrunk by a scale"
    assert_contains "$content" 'model: root.slotCount' "the carousel draws the repeating slots"
    assert_contains "$content" 'function optionAt(index: int): var' \
        "each slot maps its index onto the real option list"
    assert_contains "$content" 'return root.options[((index % root.optionCount) + root.optionCount) % root.optionCount];' \
        "with a modulo so the carousel never runs out of cards"
    assert_contains "$content" 'readonly property int selectedSlot: root.baseSlot + Visibilities.displaySelection' \
        "the shared selection position drives the carousel"
    assert_contains "$content" 'property int syncIndex: root.selectedSlot' \
        "the list's current item follows that slot"
    assert_contains "$content" 'onSyncIndexChanged: currentIndex = syncIndex' \
        "without a binding the list can break"
    assert_contains "$content" 'readonly property bool selected: index === root.selectedSlot' \
        "the highlighted card is the selected slot, not the list's initial snap"
    assert_contains "$content" 'positionViewAtIndex(currentIndex, ListView.Center)' \
        "the first opening centres the intended card"
    assert_contains "$content" 'anchors.leftMargin: root.horizontalPadding' \
        "the row starts at the sheet's leading padding"
    assert_contains "$content" 'anchors.rightMargin: root.horizontalPadding' \
        "and ends at the trailing padding"
    assert_contains "$content" 'ModeIcon {' "every card shows an icon"
    assert_contains "$content" 'icon: slot.option?.icon ?? ""' \
        "using the icon supplied by the shared options"
    assert_contains "$content" 'value: slot.option?.value ?? ""' \
        "and tells the icon whether it is the extend option"
    assert_contains "$content" 'iconScale: slot.selected ? 1.6 : 0.9' \
        "the icon grows with the selected card"
    assert_contains "$content" 'selected: slot.selected' \
        "and keeps the large selected icon composition"
    assert_contains "$content" 'label: slot.option?.iconText ?? ""' \
        "an only-display card passes its screen number into the icon"
    assert_contains "$content" 'visible: slot.selected' \
        "only the large item carries its label; the small items stay visual"
    assert_contains "$content" 'text: slot.option?.text ?? ""' "and the title"
    assert_contains "$content" 'text: slot.option?.description ?? ""' "and the description"
    assert_contains "$content" 'anchors.bottom: parent.bottom' \
        "the labels sit at the bottom of the card like the Material carousel"
    assert_contains "$content" 'font: Tokens.font.label.builders.small.size(8).build()' \
        "the caption is smaller than the title"
    assert_contains "$content" 'wrapMode: Text.NoWrap' \
        "both labels stay on one line"
    assert_eq "2" "$(printf '%s\n' "$content" | grep -c 'maximumLineCount: 1')" \
        "and both hide whatever does not fit behind an ellipsis"
    assert_eq "3" "$(printf '%s\n' "$content" | grep -c 'elide: Text.ElideRight')" \
        "the header, card title and caption all ellipsize"
    assert_eq "0" "$(printf '%s\n' "$content" | grep -c 'wrapMode: Text.WordWrap')" \
        "the caption no longer wraps to several lines"
    assert_contains "$content" 'Colours.palette.m3secondaryContainer' \
        "the selected card is called out with the accent container"
    assert_contains "$content" 'radius: Tokens.rounding.extraLarge' \
        "the Material 28dp item corner radius"
}

test_only_display_icons_carry_the_screen_number() {
    local mode_icon
    mode_icon="$(cat "$MODE_ICON")"

    assert_file_exists "$MODE_ICON"
    assert_contains "$mode_icon" 'property string label: ""' \
        "the mode icon accepts a label"
    assert_contains "$mode_icon" 'readonly property bool extend: root.value === "extend"' \
        "extend is drawn as a pair of monitors"
    assert_contains "$mode_icon" 'readonly property real pairScale: root.iconScale * (root.selected ? 0.85 : 0.5)' \
        "with the pair enlarged for the selected card"
    assert_eq "2" "$(printf '%s\n' "$mode_icon" | grep -c 'text: "monitor"')" \
        "with one monitor glyph on each side"
    assert_contains "$mode_icon" 'text: root.label' \
        "which is drawn inside the icon"
    assert_contains "$mode_icon" 'anchors.verticalCenterOffset: -Math.round(root.height * 0.08)' \
        "centred in the monitor screen, above the stand"
    assert_contains "$mode_icon" 'font.pixelSize: Math.round(root.height * (root.label.length > 1 ? 0.28 : 0.4))' \
        "and scales with the icon so single digits stay readable"
}

test_the_carousel_selection_and_actions_follow_the_hotkeys() {
    local content
    content="$(cat "$CONTENT")"

    assert_contains "$content" 'Visibilities.selectDisplayRelative(-1)' \
        "left and up walk the carousel backwards"
    assert_contains "$content" 'Visibilities.selectDisplayRelative(1)' \
        "right and down walk it forwards"
    assert_contains "$content" 'root.activate(Visibilities.displayOptionIndex)' \
        "Enter applies the selected card"
    assert_contains "$content" 'root.activate(slot.index)' \
        "clicking a card applies it like the original OSD buttons"
    assert_not_contains "$content" 'onContainsMouseChanged' \
        "a moving card must not steal the selection just because the pointer is over it"
    assert_contains "$content" 'Displays.applyMultipleModeValue(option.value)' \
        "applying uses the shared mode helper"
    assert_contains "$content" 'Displays.keepLayout()' \
        "the quick menu commits the choice instead of leaving Nexus's revert timer running"
    assert_contains "$content" 'root.visibilities.display = false' \
        "and closes the sheet afterwards"
    assert_contains "$content" 'event.key === Qt.Key_Escape' \
        "Escape still dismisses the menu"
    assert_not_contains "$content" 'property int selectedIndex' \
        "there is no second selection state outside Visibilities"
}

test_the_display_menu_has_its_own_focus_grab() {
    local visibilities drawer_visibilities
    visibilities="$(cat "$VISIBILITIES")"
    drawer_visibilities="$(cat "$DRAWER_VISIBILITIES")"

    assert_contains "$drawer_visibilities" 'property bool display' \
        "the drawer visibility set carries the display menu"
    assert_contains "$visibilities" 'readonly property bool displayOpen: displayScreen !== null' \
        "there is one owner for the menu across outputs, as with the launcher"
    assert_contains "$visibilities" 'property int displaySelection: 0' \
        "the hotkey and the carousel share one selection"
    assert_contains "$visibilities" 'readonly property int displayOptionIndex' \
        "the UI reads a bounded option index"
    assert_contains "$visibilities" 'function openDisplay(): void' "opening the menu is a service call"
    assert_contains "$visibilities" 'function closeDisplay(): void' "and so is closing it"
    assert_contains "$visibilities" 'function showDisplaySelector(): void' \
        "the hotkey has a single entry point"
    assert_contains "$visibilities" 'function selectDisplayRelative(delta: int): void' \
        "which advances without a dead end"
    assert_contains "$visibilities" 'function setDisplaySelection(index: int): void' \
        "and lets a hovered card select its nearest copy"
    assert_contains "$visibilities" 'function setDisplayOwner(visibilities: DrawerVisibilities, open: bool): void' \
        "the owner is kept in one place"
    assert_contains "$visibilities" 'if (except !== "display")' \
        "opening another transient surface closes the display menu"
    assert_contains "$visibilities" 'function onDisplayConnected(): void' \
        "a newly plugged display arrives as a hotplug"
    assert_contains "$visibilities" 'root.openDisplay();' "and opens the menu"
}

test_the_menu_has_a_header_with_settings_for_nexus() {
    local content
    content="$(cat "$CONTENT")"

    assert_contains "$content" 'import qs.modules.nexus' \
        "the header can open the Nexus window"
    assert_contains "$content" 'id: header' "the menu has a header"
    assert_contains "$content" 'anchors.topMargin: root.topPadding' \
        "the header uses the same padding at the top as the sides"
    assert_contains "$content" 'text: qsTr("Displays")' \
        "which names what is open"
    assert_contains "$content" 'icon: "settings"' \
        "with the settings action on its right"
    assert_contains "$content" 'accessibleName: qsTr("Display settings")' \
        "the settings button is named for accessibility"
    assert_contains "$content" 'WindowFactory.create(null, {' \
        "the button opens Nexus"
    assert_contains "$content" 'initialPageIdx: "displays"' \
        "directly on the Display page"
    assert_contains "$content" 'initialSubPage: "displays"' \
        "even when the platform category owns the display page instead"
    assert_contains "$content" 'root.visibilities.display = false;' \
        "while closing the quick display menu"
    assert_contains "$content" 'anchors.top: header.bottom' \
        "the carousel sits below the header"
}

test_the_drawer_window_hosts_the_bottom_sheet() {
    local panels window interactions
    panels="$(cat "$PANELS")"
    window="$(cat "$WINDOW")"
    interactions="$(cat "$INTERACTIONS")"

    assert_contains "$panels" 'import qs.modules.display as Display' \
        "Panels imports the new module"
    assert_contains "$panels" 'Display.Wrapper {' "and builds the panel"
    assert_contains "$panels" 'readonly property alias display: display' \
        "so the window and interactions can find it"
    assert_contains "$panels" '(Config.launcher.enabled && visibilities.launcher) || display.offsetScale < 1' \
        "the open menu takes the keyboard"
    assert_contains "$window" 'Visibilities.displayOpen' \
        "the overlay keeps the layer above fullscreen windows"
    assert_contains "$window" 'foreignDisplayOpen' \
        "other outputs need the dismiss click"
    assert_contains "$window" 'panel: panels.display' \
        "its background joins the shared blob surface"
    assert_contains "$window" 'dismissDisplay: root.foreignDisplayOpen' \
        "the interaction layer is told about a menu on another output"
    assert_contains "$interactions" 'function inDisplayPanel(x: real, y: real): bool' \
        "a press inside the sheet must not dismiss it"
    assert_contains "$interactions" 'Visibilities.closeDisplay();' \
        "a press outside closes it"
}

run_tests
