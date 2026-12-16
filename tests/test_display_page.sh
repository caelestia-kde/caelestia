#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVICE="$REPO_ROOT/shell/services/Displays.qml"
PAGE="$REPO_ROOT/shell/modules/nexus/pages/DisplayPage.qml"
ARRANGE="$REPO_ROOT/shell/modules/nexus/common/DisplayArrangement.qml"
IDENTIFY="$REPO_ROOT/shell/modules/nexus/common/DisplayIdentify.qml"
REGISTRY="$REPO_ROOT/shell/modules/nexus/PageCompRegistry.qml"
STATE="$REPO_ROOT/shell/modules/nexus/NexusState.qml"
MENU="$REPO_ROOT/shell/components/controls/Menu.qml"
MENU_ITEM="$REPO_ROOT/shell/components/controls/MenuItem.qml"
NEXUS="$REPO_ROOT/shell/modules/nexus/Nexus.qml"
REVERT="$REPO_ROOT/shell/modules/nexus/common/DisplayRevertDialog.qml"

test_kscreen_is_the_only_owner_of_the_layout() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'command: ["kscreen-doctor", "-j"]' \
        "the shell reads the layout from KScreen"
    assert_contains "$service" 'writeProcess.command = ["kscreen-doctor", ...settings]' \
        "and asks KScreen to change it, instead of keeping a second copy"
    assert_contains "$service" 'root.layoutApplied();' \
        "every change has to be read back and announced, so the page and the backlight both catch up"
    assert_contains "$service" 'root.outputs = []' "an unreadable layout must not look like an empty one"
    assert_contains "$service" 'root.available = false' "and has to be reported"
}

test_the_two_reads_do_not_wait_for_each_other() {
    local service
    service="$(cat "$SERVICE")"

    # The layout and the panels behind it are separate questions; asking them in series
    # means the EDID probe is blocked behind kscreen-doctor for no reason.
    assert_not_contains "$service" 'readPanels' "the probe must not be called from the layout read"
    assert_contains "$service" 'panelsProcess.running = true;' "it runs on its own"
    assert_contains "$service" 'command: ["python3", Quickshell.shellPath("scripts/panel_capabilities.py")]' \
        "and finds the outputs itself, so it needs no arguments"
}

test_the_layout_follows_plasma_settings() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'kwinoutputconfig.json' \
        "the preview watches Plasma's per-output layout file"
    assert_contains "$service" 'watchChanges: true' \
        "so a change made in System Settings reloads it"
    assert_contains "$service" 'onFileChanged' \
        "and asks KScreen for the new layout"
}

test_output_settings_map_onto_the_kscreen_cli() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" '`output.${name}.${on ? "enable" : "disable"}`' "enabling an output"
    assert_contains "$service" '`output.${name}.mode.${modeId}`' "setting a mode"
    assert_contains "$service" '`output.${name}.scale.${scale}`' "setting the scale"
    assert_contains "$service" '`output.${name}.rotation.${root.rotationName(rotation)}`' "setting the rotation"
    assert_contains "$service" '`output.${name}.hdr.${on ? "enable" : "disable"}`' "setting HDR"
    assert_contains "$service" 'readonly property var rotations: ({ 1: "none", 2: "left", 4: "inverted", 8: "right" })' \
        "KScreen reports the rotation as a power of two, and the names live in one place"
    assert_contains "$service" 'function setRotation(name: string, rotation: int): void' \
        "so the page passes the value it read, not a spelling of it"
    assert_contains "$service" 'function modesFor(output: var): var' \
        "modes are offered largest and fastest first"
}

test_the_page_is_driven_by_the_service() {
    local page
    page="$(cat "$PAGE")"

    assert_contains "$page" 'model: Displays.displayOutputs()' "the display menu lists the screens in the order the numbers use"
    assert_contains "$page" 'Displays.setEnabled(root.selected.name, checked)' "enabled switch"
    assert_contains "$page" 'Displays.setScale(root.selected.name, Number(item.value))' "scale menu"
    assert_contains "$page" 'Displays.setRotation(root.selected.name, item.value)' "rotation menu"
    assert_contains "$page" 'Displays.setHdr(root.selected.name, checked)' "HDR switch"
    assert_contains "$page" 'enabled: Displays.enabled.length > 1 || !root.selected.enabled' \
        "the last enabled screen cannot be switched off"
    assert_contains "$page" 'fallbackText:' "a scale or rotation outside the menu still shows the truth"
    assert_contains "$page" 'Launch.kcm("kcm_touchpad")' \
        "input settings stay with the KCM that owns them"
    assert_contains "$page" 'Launch.kcm("kcm_keyboard")' "and so does the keyboard"
}

test_the_best_scale_for_the_screen_is_named() {
    local page menu

    page="$(cat "$PAGE")"
    menu="$(cat "$MENU")"

    assert_contains "$page" 'function targetDpi(diagonalInches: real): real' \
        "the density aimed for follows how far a screen of that size sits from the eye"
    assert_contains "$page" 'const ideal = pixels / inches / root.targetDpi(inches);' \
        "which turns the panel's own density into the scale that suits it"
    assert_contains "$page" 'const sizeMm = output?.sizeMM;' \
        "reading the size the compositor already reports for the screen"
    assert_contains "$page" 'if (pixels === 0 || millimetres === 0)' \
        "and leaving a panel that reports no size without a recommendation rather than a guess"
    assert_contains "$page" 'recommended: root.recommendedScaleItem(root.selected)' \
        "the scale menu is pointed at that preset"
    assert_contains "$menu" 'qsTr("(Recommended)")' "which the menu says next to it"
    assert_contains "$menu" 'property MenuItem recommended: null' \
        "and only for a menu that was pointed at one"
}

test_a_layout_that_cannot_be_read_is_taken_back() {
    local service nexus revert

    service="$(cat "$SERVICE")"
    nexus="$(cat "$NEXUS")"
    revert="$(cat "$REVERT")"

    assert_contains "$service" 'readonly property int revertSeconds: 10' \
        "a new layout is given ten seconds before it is undone"
    assert_contains "$service" 'readonly property bool awaitingKeep: root.revertSecondsLeft > 0' \
        "the countdown is the whole of the state a prompt waits on"
    assert_contains "$service" 'root.previousLayout = root.layoutSettings();' \
        "the layout that was there is kept before the new one replaces it"
    assert_contains "$service" 'writeProcess.command = ["kscreen-doctor", ...previous];' \
        "and is put back through the same CLI it was read from"
    assert_contains "$revert" 'onConfirmed: Displays.keepLayout()' "Keep ends the countdown"
    assert_contains "$revert" 'onCancelled: Displays.revertLayout()' "Revert undoes it at once"
    assert_contains "$revert" 'dismissible: false' "and it cannot be dismissed without answering"
    assert_contains "$nexus" 'function onAwaitingKeepChanged(): void' \
        "the prompt is shown over whatever page made the change"
}

test_resolution_and_refresh_rate_are_selectors() {
    local page
    page="$(cat "$PAGE")"

    assert_contains "$page" 'label: qsTr("Resolution")' "resolution is chosen in place"
    assert_contains "$page" 'label: qsTr("Refresh rate")' "and so is the refresh rate"
    assert_contains "$page" 'menuItems: resolutionVariants.instances' \
        "the resolution is picked from a menu, like the scale"
    assert_contains "$page" 'menuItems: refreshRateVariants.instances' \
        "and the refresh rate is picked from its own menu"
    assert_contains "$page" 'model: root.resolutionOptions(root.selected)' \
        "the resolution menu lists the sizes the screen reports"
    assert_contains "$page" 'model: root.refreshRateOptions(root.selected)' \
        "the refresh menu lists the rates for the chosen size"
    assert_not_contains "$page" 'ButtonGroupRow {' \
        "the modes are no longer drawn as rows of buttons"
    assert_contains "$page" 'function resolutionOptions(output: var): var' \
        "one menu entry per pixel size, not one per mode"
    assert_contains "$page" 'function refreshRateOptions(output: var): var' \
        "and one refresh-rate entry per mode at the current size"
    assert_contains "$page" 'function selectResolution(output: var, resolution: string): void' \
        "choosing a resolution applies the matching mode"
    assert_contains "$page" 'function selectRefreshRate(output: var, rate: int): void' \
        "and so does choosing a refresh rate"
    assert_contains "$page" 'root.resolutionKey(mode) === resolution' \
        "the resolution is matched against the mode it came from"
    assert_contains "$page" 'Math.round(mode.refreshRate) === rate' \
        "the refresh rate is matched with the rounding the label uses"
    assert_contains "$page" 'Displays.setMode(output.name, String(target.id))' \
        "the choice is applied through the service, as the old list did"
    assert_not_contains "$page" 'openSubPage("displayModes")' \
        "and the mode list is no longer a subpage to navigate to"
}

test_displays_share_one_settings_group() {
    local page
    page="$(cat "$PAGE")"

    assert_contains "$page" 'title: qsTr("Display settings")' \
        "one settings group holds every screen's controls"
    assert_contains "$page" 'label: qsTr("Display")' \
        "and a selector chooses which screen they configure"
    assert_contains "$page" 'menuItems: displayVariants.instances' \
        "the selector lists the connected displays"
    assert_not_contains "$page" 'delegate: SettingsSection' \
        "instead of repeating a whole settings section for each screen"
    assert_contains "$page" 'onSelected: item => root.selectedOutput = String(item.value)' \
        "choosing a display switches the settings below it"
}

test_the_arrangement_can_be_dragged() {
    local page arrange
    page="$(cat "$PAGE")"
    arrange="$(cat "$ARRANGE")"

    assert_contains "$page" 'DisplayArrangement {' \
        "the arrangement preview is part of the display page"
    assert_contains "$page" 'onDisplayMoved: (name, x, y) => Displays.setPosition(name, x, y)' \
        "a dropped display writes its new position through the service"
    assert_contains "$arrange" 'Displays.outputGeometry(output)' \
        "the preview uses the logical layout KScreen reports"
    assert_contains "$arrange" 'Displays.displayIndex(output)' \
        "each screen carries the number the identify overlay shows"
    assert_contains "$arrange" 'model: root.outputs' \
        "the delegates stay stable while a dragged card rescales the layout"
    assert_contains "$arrange" 'root.draggedName = box.name' \
        "the dragged card is identified by its box"
    assert_contains "$arrange" 'root.dragOriginalX = box.layoutX' \
        "the drag starts from the card's current logical position"
    assert_contains "$arrange" 'const rawX = Math.round(root.dragOriginalX + (mouse.x - root.pressX) / root.dragScale)' \
        "the pointer is converted to a logical position on every move"
    assert_contains "$arrange" 'const settled = root.settlePlacement(box, rawX, rawY)' \
        "and the card magnetically takes a valid position while the pointer is still down"
    assert_contains "$arrange" 'return root.previewBoxes(items, root.mappingFor(items))' \
        "the canvas is refitted live, so card sizes and centering follow the drag"
    assert_contains "$arrange" 'property real dragScale' \
        "the pointer mapping stays stable while the canvas refits"
    assert_contains "$arrange" 'largestWidth / 2' \
        "the canvas reserves room beside the displays for dragging"
    assert_contains "$arrange" 'root.displayMoved(root.draggedName, Math.round(root.dragTargetX), Math.round(root.dragTargetY))' \
        "only the final live target is committed to KScreen on release"
    assert_contains "$arrange" 'Behavior on draggedX' \
        "a side switch animates horizontally"
    assert_contains "$arrange" 'Behavior on draggedY' \
        "and vertically"
    assert_contains "$arrange" 'property real dragTargetX' \
        "the animated card keeps its final target separately from the displayed position"
    assert_contains "$arrange" 'if (root.pressActive)' \
        "external KScreen updates cannot cancel a drag"
    assert_contains "$arrange" 'Qt.OpenHandCursor' \
        "hovering a display shows the move cursor"
    assert_contains "$arrange" 'Qt.ClosedHandCursor' \
        "and holding it closes the hand"
}

test_the_canvas_leaves_room_for_a_drag() {
    check_qml_function "the canvas leaves half the largest display beside the arrangement" "$ARRANGE" mappingFor '
globalThis.Tokens = { padding: { large: 10 } };
globalThis.root = { width: 600, height: 400, actionHeight: 20, footerHeight: 0, outputs: [{}, {}] };
const mapping = globalThis.mappingFor([
    { layoutX: 0, layoutY: 0, layoutWidth: 1000, layoutHeight: 500 },
    { layoutX: 1000, layoutY: 0, layoutWidth: 1000, layoutHeight: 500 }
]);
assert.ok(Math.abs(mapping.scale - 580 / 3000) < 1e-9);
assert.ok(Math.abs(mapping.offsetX - (10 + 500 * mapping.scale)) < 1e-9);
'
}

test_a_live_drag_cannot_overlap_a_neighbour() {
    check_qml_function "a live-settled card never covers another display" "$ARRANGE" snapPosition '
globalThis.root = {
    boxes: [
        { name: "top", layoutX: 0, layoutY: 0, layoutWidth: 2560, layoutHeight: 1440 },
        { name: "bottom", layoutX: 504, layoutY: 1440, layoutWidth: 1707, layoutHeight: 1067 }
    ]
};
const box = globalThis.root.boxes[1];
const target = globalThis.snapPosition(box, 1000, 1000, { sideLimit: Infinity, alignLimit: 10 });
const top = globalThis.root.boxes[0];
assert.ok(!(Math.min(target.x + box.layoutWidth, top.layoutX + top.layoutWidth) - Math.max(target.x, top.layoutX) > 1
    && Math.min(target.y + box.layoutHeight, top.layoutY + top.layoutHeight) - Math.max(target.y, top.layoutY) > 1));
assert.strictEqual(target.y, top.layoutY + top.layoutHeight);
assert.ok(target.x + box.layoutWidth > top.layoutX && target.x < top.layoutX + top.layoutWidth);
'
}

test_a_neighbour_magnet_only_pulls_when_close() {
    check_qml_function "a neighbour is only magnetic when the card is close" "$ARRANGE" snapPosition '
globalThis.root = {
    boxes: [
        { name: "top", layoutX: 0, layoutY: 0, layoutWidth: 2560, layoutHeight: 1440 },
        { name: "bottom", layoutX: 504, layoutY: 1440, layoutWidth: 1707, layoutHeight: 1067 }
    ]
};
const box = {
    name: "bottom",
    layoutX: 504,
    layoutY: 1440,
    layoutWidth: 1707,
    layoutHeight: 1067
};
assert.deepStrictEqual(globalThis.snapPosition(box, 504, 1520, { sideLimit: 10, alignLimit: 10 }), { x: 504, y: 1520 });
assert.deepStrictEqual(globalThis.snapPosition(box, 504, 1700, { sideLimit: 100, alignLimit: 20 }), { x: 504, y: 1700 });
assert.deepStrictEqual(globalThis.snapPosition(box, 430, -1060, { sideLimit: 40, alignLimit: 40 }), { x: 427, y: -1067 });
assert.deepStrictEqual(globalThis.snapPosition(box, 0, 1448, { sideLimit: 10, alignLimit: 10 }), { x: 0, y: 1440 });
'
}

test_three_displays_snap_into_a_grid() {
    check_qml_function "a third screen joins the others below the middle one" "$ARRANGE" snapPosition '
globalThis.root = {
    boxes: [
        { name: "left", layoutX: 0, layoutY: 0, layoutWidth: 1000, layoutHeight: 800 },
        { name: "middle", layoutX: 1000, layoutY: 0, layoutWidth: 1000, layoutHeight: 800 },
        { name: "right", layoutX: 2000, layoutY: 0, layoutWidth: 1000, layoutHeight: 800 }
    ]
};
const box = root.boxes[2];
assert.deepStrictEqual(globalThis.snapPosition(box, 1500, 900), { x: 1500, y: 800 });
'
}

test_identify_and_detect_are_available() {
    local page identify arrange
    page="$(cat "$PAGE")"
    arrange="$(cat "$ARRANGE")"
    identify="$(cat "$IDENTIFY")"

    assert_contains "$page" 'function identify(): void' "there is an identify action"
    assert_contains "$page" 'root.identifyVisible = true' "it shows the identification overlay"
    assert_contains "$page" 'DisplayIdentify {}' "the overlay is loaded only while identifying"
    assert_contains "$page" 'onIdentifyRequested: root.identify()' \
        "the arrangement's identify button reaches the page"
    assert_contains "$page" 'onDetectRequested: Displays.refresh()' \
        "and its detect button asks KScreen again"
    assert_contains "$arrange" 'text: qsTr("Identify")' \
        "the identify button lives inside the arrangement block"
    assert_contains "$arrange" 'text: qsTr("Detect")' \
        "together with detect"
    assert_contains "$arrange" 'onClicked: root.identifyRequested()' \
        "the identify button reports the request"
    assert_contains "$arrange" 'onClicked: root.detectRequested()' \
        "and so does detect"
    assert_contains "$identify" 'WlrLayershell.layer: WlrLayer.Overlay' \
        "the identifying numbers sit over every screen"
    assert_contains "$identify" 'model: Screens.screens' \
        "and one overlay is made for each screen"
    assert_contains "$identify" 'Displays.displayIndex(window.output)' \
        "matching the arrangement and selector numbering"
    assert_contains "$identify" 'Displays.displayName(window.output)' \
        "with the monitor's own name"
}

test_multiple_display_modes_and_primary_action() {
    local page service arrange menu_item menu
    page="$(cat "$PAGE")"
    service="$(cat "$SERVICE")"
    arrange="$(cat "$ARRANGE")"
    menu_item="$(cat "$MENU_ITEM")"
    menu="$(cat "$MENU")"

    assert_contains "$page" 'label: qsTr("Multiple displays")' "the arrangement offers the Windows modes"
    assert_contains "$page" 'footer: Component {' \
        "which live inside the arrangement block at the bottom"
    assert_contains "$page" 'footerActive: Displays.connected.length > 1' \
        "and are shown only while there is more than one screen"
    assert_contains "$arrange" 'property Component footer: null' \
        "the arrangement hosts a footer component"
    assert_contains "$arrange" 'anchors.bottom: parent.bottom' \
        "anchored under the drag preview"
    assert_contains "$arrange" 'anchors.bottom: footerLoader.top' \
        "with a separator between the arrangement and the mode row"
    assert_contains "$page" 'menuItems: multipleModeVariants.instances' "through a menu"
    assert_contains "$page" 'model: Displays.multipleModeOptions()' \
        "the entries come from the service so another page can offer the same menu"
    assert_contains "$page" 'readonly property string modeValue: Displays.multipleModeValue()' \
        "and the current value is shared the same way"
    assert_not_contains "$page" 'function multipleModeOptions(): var' \
        "the page no longer keeps its own copy of the entries"
    assert_not_contains "$page" 'applyMultipleModeValue' \
        "extend and duplicate still name the selected screen here"
    assert_contains "$service" 'text: qsTr("Extend")' "extend"
    assert_contains "$service" 'text: qsTr("Duplicate")' "duplicate"
    assert_contains "$service" 'text: qsTr("Only display %1").arg(root.displayIndex(output))' \
        "each screen gets its own use-only entry"
    assert_contains "$service" 'icon: "splitscreen_landscape"' \
        "extend carries its carousel icon"
    assert_contains "$service" 'icon: "tv_displays"' \
        "duplicate carries its carousel icon"
    assert_contains "$service" 'icon: "monitor"' \
        "each use-only entry carries the monitor icon"
    assert_contains "$service" 'iconText: String(root.displayIndex(output))' \
        "and the number that belongs inside it"
    assert_contains "$service" 'description: root.displayName(output)' \
        "which names the screen without repeating its number"
    assert_contains "$page" 'description: modelData.description ?? ""' \
        "the menu item carries the small description line"
    assert_contains "$menu_item" 'property string description: ""' \
        "menu entries can have a secondary description"
    assert_contains "$menu" 'text: item.modelData?.description ?? ""' \
        "and the menu draws it under the label"
    assert_contains "$page" 'Displays.setMultipleMode(target, "only")' \
        "choosing one screen applies use-only mode for it"
    assert_contains "$page" 'Displays.setMultipleMode(root.selected.name, value)' \
        "while extend and duplicate keep the selected screen"
    assert_contains "$page" 'text: qsTr("Make this my main display")' \
        "the selected display can become the primary one"
    assert_contains "$page" 'Displays.makePrimary(root.selected.name)' \
        "which is a single KScreen setting"
    assert_contains "$service" 'function setMultipleMode(name: string, mode: string): void'
    assert_contains "$service" 'function makePrimary(name: string): void'
}

test_the_monitor_identity_is_shown() {
    local page service
    page="$(cat "$PAGE")"
    service="$(cat "$SERVICE")"

    assert_contains "$page" 'function displayCaption(output: var): string' \
        "the page builds a human identity from the EDID"
    assert_contains "$page" 'Displays.displayManufacturer(output)' \
        "including the real manufacturer"
    assert_contains "$page" 'Displays.displayModel(output)' \
        "and the model name"
    assert_contains "$page" 'function displayMenuLabel(output: var): string' \
        "the display selector uses the same identity"
    assert_contains "$page" 'function displayLabel(output: var): string' \
        "and the page still has its local label fallback"
    assert_contains "$page" 'text: root.displayMenuLabel(modelData)' \
        "instead of showing the connector name as the main label"
    assert_contains "$service" 'function displayManufacturer(output: var): string'
    assert_contains "$service" 'function displayModel(output: var): string'
}

test_the_page_is_registered_next_to_its_neighbours() {
    local registry state
    registry="$(cat "$REGISTRY")"
    state="$(cat "$STATE")"

    assert_contains "$registry" 'key: "displays"' "the page has to exist in the registry"
    assert_contains "$registry" 'label: qsTr("Connections & Devices")' "and sit with the hardware pages"
    assert_contains "$registry" 'function categoryIdxForKey(key: string): int' \
        "category indices are looked up, never hardcoded"
    assert_contains "$registry" 'Component { DisplayPage {} }' "the page has to be registered"
    assert_not_contains "$registry" 'DisplayModesPage' \
        "the inline selectors replace the mode subpage"
    assert_not_contains "$state" 'selectedOutput' \
        "and nothing has to remember which screen that subpage edited"

    local registry_bluetooth registry_displays registry_audio
    registry_bluetooth="$(grep -n 'key: "bluetoothPairing"' "$REGISTRY" | cut -d: -f1)"
    registry_displays="$(grep -n 'key: "displays"' "$REGISTRY" | head -n1 | cut -d: -f1)"
    registry_audio="$(grep -n 'key: "audio"' "$REGISTRY" | cut -d: -f1)"
    assert_eq "yes" "$([ "$registry_bluetooth" -lt "$registry_displays" ] && [ "$registry_displays" -lt "$registry_audio" ] && echo yes)" \
        "display and audio follow connectivity in the registry"
}

SCRIPT="$REPO_ROOT/shell/scripts/panel_capabilities.py"
BRIGHTNESS="$REPO_ROOT/shell/services/Brightness.qml"
PYTHON="$(command -v python3 || command -v python)"

test_hdr_is_only_offered_for_a_panel_that_claims_it() {
    local service page
    service="$(cat "$SERVICE")"
    page="$(cat "$PAGE")"

    assert_contains "$service" 'function supportsHdr(output: var): bool' \
        "HDR must not be offered on a screen that cannot show it"
    assert_contains "$service" 'root.panels[output?.name]?.hdr === true' \
        "and only a panel that says so counts"
    assert_contains "$service" 'Quickshell.shellPath("scripts/panel_capabilities.py")' \
        "the claim comes from the panel's own EDID, not from KScreen"
    assert_contains "$page" 'visible: Displays.supportsHdr(root.selected)' \
        "so the switch is absent when the panel is silent"
}

test_hdr_takes_the_wide_gamut_with_it() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'output.${name}.hdr.${on ? "enable" : "disable"}' "HDR is set"
    assert_contains "$service" 'output.${name}.wcg.${on ? "enable" : "disable"}' \
        "together with the wide colour gamut, the way KDE's own switch does it"
}

test_brightness_survives_a_layout_change() {
    local brightness
    brightness="$(cat "$BRIGHTNESS")"

    assert_contains "$brightness" 'function reassertBrightness(): void' \
        "a layout change must not throw away the brightness the user chose"
    assert_contains "$brightness" 'target: Displays' "the trigger is the display service"
    assert_contains "$brightness" 'function onLayoutApplied(): void' "announcing an applied layout"
    assert_contains "$brightness" 'if (monitor && !monitor.reasserting && monitor.brightness !== value)' \
        "KWin resetting the panel must not be mistaken for the user dimming it"
    assert_contains "$brightness" 'readonly property real reassertNudge: 0.01' \
        "the nudge is a named step, not a number buried in the timer"
    assert_contains "$brightness" 'const value = settling ? target : (target >= 1 ? target - monitor.reassertNudge : target + monitor.reassertNudge)' \
        "KWin ignores a write it already holds, so the panel is nudged off the value first"
    assert_contains "$brightness" 'monitor.writeBrightness(value)' \
        "and the brightness written back to the panel"
}

test_the_edid_decides_what_the_panel_can_show() {
    if [ -z "$PYTHON" ]; then
        skip_test "python3 not installed"
        return
    fi

    local dir hdr sdr
    dir="$("$PYTHON" - <<'PY'
import tempfile

print(tempfile.mkdtemp())
PY
)"
    "$PYTHON" - "$dir" <<'PY'
import sys
from pathlib import Path

out = Path(sys.argv[1])


def edid(eotf):
    base = bytearray(128)
    base[0:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
    base[126] = 1  # one CTA extension
    # An extended-tag block carrying the HDR Static Metadata payload and its EOTF byte.
    blocks = bytes([0xE6, 0x06, eotf, 0x01, 0x7A, 0x7A, 0x52])
    cta = bytearray(128)
    cta[0] = 0x02
    cta[1] = 0x03
    cta[2] = 4 + len(blocks)
    cta[4:4 + len(blocks)] = blocks
    return bytes(base) + bytes(cta)


(out / "hdr.edid").write_bytes(edid(0x05))  # SDR and PQ
(out / "sdr.edid").write_bytes(edid(0x01))  # SDR only
PY

    hdr="$("$PYTHON" "$SCRIPT" --file "$dir/hdr.edid")"
    sdr="$("$PYTHON" "$SCRIPT" --file "$dir/sdr.edid")"

    assert_contains "$hdr" '"hdr": true' "a panel offering the PQ transfer function can do HDR"
    assert_contains "$sdr" '"hdr": false' "a panel describing only the SDR range cannot"

    rm -rf "$dir"
}

test_primary_position_and_mirror_map_onto_the_kscreen_cli() {
    local service page
    service="$(cat "$SERVICE")"
    page="$(cat "$PAGE")"

    assert_contains "$service" '`output.${name}.primary`' "setting the primary output"
    assert_contains "$service" '`output.${name}.mirror.${target || "none"}`' "mirroring an output"
    assert_contains "$service" 'function setPrimary(name: string): void' \
        "the page calls a setter rather than spelling the command"
    assert_contains "$service" 'function setMirror(name: string, target: string): void'
    assert_contains "$service" 'const pos = root.positionFor(output);' \
        "the previous layout restores positions as well as modes"
    assert_contains "$service" 'output.${output.name}.position.${pos.x},${pos.y}' \
        "KScreen reports position as a pos object, not x/y"
    assert_contains "$service" 'output.${output.name}.primary' \
        "and which output was primary"
    assert_contains "$service" 'const best = root.ordered.find(output => output.priority === 1);' \
        "primary output is the enabled one with priority 1"

    assert_contains "$page" 'text: qsTr("Make this my main display")'
    assert_contains "$page" 'Displays.makePrimary(root.selected.name)'
    assert_contains "$page" 'label: qsTr("Mirror")'
    assert_contains "$page" 'Displays.setMirror(root.selected.name, String(item.value))'
    assert_contains "$page" 'visible: root.selected.name.length > 0 && root.selected.enabled && Displays.enabled.length > 1' \
        "mirror only means something with two enabled screens on"
    assert_contains "$page" 'model: root.mirrorOptions' \
        "menu entries come from the selected screen's mirror choices"
}

test_extra_display_controls_map_onto_kscreen_and_services() {
    local service page placement overlay loader general
    service="$(cat "$SERVICE")"
    page="$(cat "$PAGE")"
    placement="$(cat "$REPO_ROOT/shell/services/WindowPlacement.qml")"
    overlay="$(cat "$REPO_ROOT/shell/modules/drawers/IdentifyOverlay.qml")"
    loader="$(cat "$REPO_ROOT/shell/modules/ServiceLoader.qml")"
    general="$(cat "$REPO_ROOT/shell/plugin/src/Caelestia/Config/generalconfig.hpp")"

    assert_contains "$service" '`output.${name}.vrrpolicy.${root.vrrPolicies[policy] ?? "never"}`' \
        "variable refresh rate uses the kscreen vrrpolicy option"
    assert_contains "$service" '`output.${name}.rgbrange.${root.rgbRanges[range] ?? "automatic"}`' \
        "RGB range uses the kscreen rgbrange option"
    assert_contains "$service" '`output.${name}.iccprofile.${path || ""}`' \
        "the colour profile uses the kscreen iccprofile option"
    assert_contains "$service" 'function setProjection(mode: string): void' \
        "projection sets the whole desktop atomically"
    assert_contains "$service" '`output.${output.name}.mirror.${primaryName}`' \
        "duplicate mirrors every other output to the primary"
    assert_contains "$service" 'function identifyOutput(name: string): void' \
        "identify flashes a single screen"
    assert_contains "$service" 'interval: 2000' \
        "and clears itself after a moment"

    assert_contains "$page" 'label: qsTr("Multiple displays")'
    assert_contains "$page" 'qsTr("Variable refresh rate")'
    assert_contains "$page" 'Displays.setVrr(root.selected.name, item.value)'
    assert_contains "$page" 'qsTr("RGB range")'
    assert_contains "$page" 'Displays.setRgbRange(root.selected.name, item.value)'
    assert_contains "$page" 'qsTr("Color profile")'
    assert_contains "$page" 'Displays.setIccProfile(root.selected.name, text)'
    assert_contains "$page" 'qsTr("Identify")'
    assert_contains "$page" 'Displays.identifyOutput(root.selected.name)'
    assert_contains "$page" 'qsTr("Remember window locations")'
    assert_contains "$page" 'qsTr("Minimize windows on disconnect")'

    assert_contains "$overlay" 'Displays.identifyTarget === win.modelData.name' \
        "the overlay only shows on the identified screen"
    assert_contains "$overlay" 'WlrLayershell.layer: WlrLayer.Overlay' \
        "and sits above ordinary windows"
    assert_contains "$loader" 'WindowPlacement;' "the placement service must start with the shell"
    assert_contains "$general" 'CONFIG_PROPERTY(bool, rememberWindowLocations, true)'
    assert_contains "$general" 'CONFIG_PROPERTY(bool, minimizeOnMonitorDisconnect, false)'

    assert_contains "$placement" 'function rememberCurrent(): void' \
        "window geometry is remembered per screen set"
    assert_contains "$placement" 'function restoreSaved(): void' \
        "and restored when the same screens return"
    assert_contains "$placement" 'workspace.windowList()' \
        "restore goes through a KWin script, which is what can move a window"
    assert_contains "$placement" 'function minimizeDisconnected(previous: string): void' \
        "windows on a disappeared screen are minimized when asked"
    assert_contains "$placement" 'root.placements[root.signature] = root._saved' \
        "addresses are keyed by the sorted set of connected outputs"
    assert_contains "$placement" 'property bool _pendingRestore: false' \
        "a reconnect must not let the debounced save overwrite the placement it is about to restore"
    assert_contains "$placement" 'if (root._pendingRestore || !GlobalConfig.general.rememberWindowLocations)' \
        "store() has to hold off while a restore is pending"
    assert_not_contains "$placement" 'if (win.output !== target.output)' \
        "a window KWin moved to another screen during the disconnect still has to be restored"
    assert_contains "$placement" 'for (const entry of root.indexWindows(Kwin.windowList))' \
        "minimize-on-disconnect matches windows by identity against the last saved placement"

    assert_contains "$service" 'const source = root.enabled.find(o => o.id === sourceId);' \
        "only the clone carries replicationSource; the mirror source must not look mirrored"
    assert_not_contains "$service" 'output?.clones' \
        "the source's clones list is not what it mirrors"
    assert_contains "$service" 'const primaryName = root.primary?.name ?? root.ordered[0]?.name ?? "";' \
        "projection falls back to the KDE-ordered first output, not kscreen's list order"

    assert_contains "$page" 'model: root.mirrorOptions' \
        "the mirror menu is rebuilt from the selected screen's choices"
}

run_tests
