#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HEADER="$REPO_ROOT/shell/plugin/src/Caelestia/Services/kscreenosdbridge.hpp"
SOURCE="$REPO_ROOT/shell/plugin/src/Caelestia/Services/kscreenosdbridge.cpp"
SERVICES_CMAKE="$REPO_ROOT/shell/plugin/src/Caelestia/Services/CMakeLists.txt"
SHELL_QML="$REPO_ROOT/shell/shell.qml"
SHORTCUTS="$REPO_ROOT/shell/modules/Shortcuts.qml"
DEFAULTS="$REPO_ROOT/shell/plugin/src/Caelestia/Config/keybindsdefaults.hpp"

test_the_bridge_exports_kscreens_osd_interface() {
    assert_file_exists "$HEADER"
    assert_file_exists "$SOURCE"

    assert_file_contains "$HEADER" 'Q_CLASSINFO("D-Bus Interface", "org.kde.kscreen.osdService")' \
        "the adaptor should implement KScreen's OSD interface"
    assert_file_contains "$HEADER" 'class KscreenOsdAdaptor : public QDBusAbstractAdaptor' \
        "the adaptor should be a QDBusAbstractAdaptor"
    assert_file_contains "$HEADER" 'void showActionSelector();' "showActionSelector should be exported"
    assert_file_contains "$HEADER" 'void hideOsd();' "hideOsd should be exported"

    assert_file_contains "$HEADER" 'class KscreenOsdBridge : public QObject' \
        "the bridge should be a QObject"
    assert_file_contains "$HEADER" 'QML_ELEMENT' "the bridge should be exposed to QML"
    assert_file_contains "$HEADER" 'void actionSelectorRequested();' "showActionSelector needs a QML signal"
    assert_file_contains "$HEADER" 'void hideRequested();' "hideOsd needs a QML signal"

    assert_file_contains "$SOURCE" 'emit m_bridge->actionSelectorRequested();' \
        "showActionSelector should emit actionSelectorRequested"
    assert_file_contains "$SOURCE" 'emit m_bridge->hideRequested();' \
        "hideOsd should emit hideRequested"
}

test_the_bridge_claims_and_releases_the_dbus_name() {
    assert_file_contains "$SOURCE" 'registerObject(QStringLiteral("/org/kde/kscreen/osdService"), this)' \
        "the bridge should export KScreen's OSD object path"
    assert_file_contains "$SOURCE" 'registerService(QStringLiteral("org.kde.kscreen.osdService"))' \
        "the bridge should claim KScreen's OSD service name"
    assert_file_contains "$SOURCE" 'Could not acquire' "a failed takeover should warn instead of crashing"
    assert_file_contains "$SOURCE" 'unregisterService(QStringLiteral("org.kde.kscreen.osdService"))' \
        "the destructor should release the service name"
    assert_file_contains "$SOURCE" 'unregisterObject(QStringLiteral("/org/kde/kscreen/osdService"))' \
        "the destructor should release the object path"

    assert_file_contains "$SERVICES_CMAKE" 'kscreenosdbridge.cpp' "the bridge source should be compiled"
    assert_file_contains "$SERVICES_CMAKE" 'kscreenosdbridge.hpp' "the bridge header should be listed"
}

test_the_shell_hooks_the_bridge_to_the_display_menu() {
    local shell
    shell="$(cat "$SHELL_QML")"

    assert_contains "$shell" 'import Caelestia.Services as CaelestiaServices' \
        "the services import should be aliased away from the local services directory"
    assert_eq "1" "$(printf '%s\n' "$shell" | grep -c 'CaelestiaServices.KscreenOsdBridge {')" \
        "the bridge should be instantiated exactly once"
    assert_contains "$shell" 'onActionSelectorRequested: Visibilities.showDisplaySelector()' \
        "KScreen's action selector should open the menu or advance its selection"
    assert_contains "$shell" 'onHideRequested: Visibilities.closeDisplay()' \
        "KScreen's hide should close Caelestia's display menu"
}

test_the_display_shortcut_advances_the_display_menu() {
    local shortcuts block
    shortcuts="$(cat "$SHORTCUTS")"
    block="$(awk '/name: "display"/ { capture = 1 } capture { print } capture && /^    }/ { exit }' "$SHORTCUTS")"

    assert_contains "$block" 'description: qsTr("Display arrangement")' \
        "the shortcut should reuse the translated display arrangement string"
    assert_contains "$block" 'onPressed: Visibilities.showDisplaySelector()' \
        "the shortcut should open the menu or advance the selection while it is open"
    assert_not_contains "$block" 'Visibilities.closeDisplay()' \
        "the hotkey must not close the menu like a toggle"
    assert_eq "0" "$(printf '%s\n' "$block" | grep -c '^[[:space:]]*key:')" \
        "KeybindsModel should own the key, so the shortcut must not set one"

    assert_file_contains "$DEFAULTS" 'QStringLiteral("display"), QStringLiteral("Meta+P; Display")' \
        "the default should claim KDE's switch-display shortcut"
}

test_the_display_selection_cycles_and_uses_the_current_mode() {
    local visibilities
    visibilities="$(cat "$REPO_ROOT/shell/services/Visibilities.qml")"

    assert_contains "$visibilities" 'function showDisplaySelector(): void' \
        "the shared hotkey entry point exists"
    assert_contains "$visibilities" 'selectDisplayRelative(1);' \
        "an open menu advances one entry on each hotkey press"
    assert_contains "$visibilities" 'function selectDisplayRelative(delta: int): void' \
        "relative movement wraps forever"
    assert_contains "$visibilities" 'function setDisplaySelection(index: int): void' \
        "hovering or clicking a card selects its nearest copy"
    assert_contains "$visibilities" 'readonly property int displayOptionIndex' \
        "the carousel gets a bounded option index"
    assert_contains "$visibilities" 'if (displayOpen)' \
        "opening twice through the hotkey must not reset the selection"
    assert_contains "$visibilities" 'const current = options.findIndex(option => option.value === Displays.multipleModeValue());' \
        "a fresh opening starts on the current layout"
    assert_contains "$visibilities" 'root.displaySelection = current >= 0 ? current : 0;' \
        "and stores it in the shared selection"

    check_qml_function "relative selection keeps the raw position unwrapped" "$REPO_ROOT/shell/services/Visibilities.qml" selectDisplayRelative '
globalThis.root = { displayOpen: true, displaySelection: 0 };
globalThis.Displays = { multipleModeOptions: () => [{}, {}, {}, {}] };
globalThis.displayOpen = true;
globalThis.selectDisplayRelative(1);
assert.strictEqual(root.displaySelection, 1);
globalThis.selectDisplayRelative(-1);
assert.strictEqual(root.displaySelection, 0);
globalThis.displayOpen = false;
globalThis.selectDisplayRelative(1);
assert.strictEqual(root.displaySelection, 0);
'
    check_qml_function "hovering a far card takes the shortest way round" "$REPO_ROOT/shell/services/Visibilities.qml" setDisplaySelection '
globalThis.root = { displaySelection: 0, displayOptionIndex: 0 };
globalThis.Displays = { multipleModeOptions: () => [{}, {}, {}, {}] };
globalThis.setDisplaySelection(3);
assert.strictEqual(root.displaySelection, -1);
root.displayOptionIndex = 3;
globalThis.setDisplaySelection(0);
assert.strictEqual(root.displaySelection, 0);
root.displaySelection = 4;
root.displayOptionIndex = 0;
globalThis.setDisplaySelection(3);
assert.strictEqual(root.displaySelection, 3);
'
    check_qml_function "the hotkey opens once, then advances instead of closing" "$REPO_ROOT/shell/services/Visibilities.qml" showDisplaySelector '
let opened = 0;
let advanced = 0;
globalThis.openDisplay = () => opened++;
globalThis.selectDisplayRelative = delta => {
    advanced += delta;
};
globalThis.displayOpen = false;
globalThis.showDisplaySelector();
assert.strictEqual(opened, 1);
assert.strictEqual(advanced, 0);
globalThis.displayOpen = true;
globalThis.showDisplaySelector();
assert.strictEqual(opened, 1);
assert.strictEqual(advanced, 1);
'
}

run_tests
