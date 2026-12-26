#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VIS="$REPO_ROOT/shell/services/Visibilities.qml"
GRID="$REPO_ROOT/shell/modules/overview/WindowGrid.qml"
DOCK="$REPO_ROOT/shell/modules/bar/popouts/DockContext.qml"
DOCK_MODEL="$REPO_ROOT/shell/services/DockManager.qml"
KWIN="$REPO_ROOT/shell/services/Kwin.qml"
WINDOWS_PORT="$REPO_ROOT/shell/plugin/src/Caelestia/Port/windowsport.cpp"

test_overview_can_be_limited_to_one_application() {
    local vis
    vis="$(cat "$VIS")"

    assert_contains "$vis" 'property var overviewAppFilter: []' \
        "Visibilities should hold the overview's application filter"
    assert_contains "$vis" 'function showAppWindows(names: var): void' \
        "Visibilities should be able to open the overview for one application"
    assert_contains "$vis" 'overviewAppFilter = [];' \
        "closing the overview must clear the filter, or the next open is still filtered"
}

test_one_query_feeds_both_the_grid_and_the_selection() {
    local grid
    grid="$(cat "$GRID")"

    assert_contains "$grid" 'function gridWindows(wsId: int): var' \
        "one function describes what a page lays out"
    assert_contains "$grid" 'DesktopPort.windows.windowMatchesApp(w, filter)' \
        "the grid must filter through the shared matcher"
    assert_contains "$grid" 'const filter = Visibilities.overviewAppFilter' \
        "the filter must be read inside the binding, or the grid never re-evaluates"
    assert_contains "$grid" 'return root.gridWindows(DesktopPort.workspaces.list[listView.currentIndex].index)' \
        "the selection must read the same query as the page, not its own copy"
    assert_contains "$grid" 'const arr = root.gridWindows(wsId)' \
        "the rendered cards must come from that query too"
    assert_contains "$grid" 'on_AppFilterChanged: _updateWsWindows()' \
        "the rendered window cards must re-run when the filter changes"
}

test_the_matcher_lives_on_the_windows_port() {
    local port
    port="$(cat "$WINDOWS_PORT")"

    assert_contains "$port" 'bool WindowsPort::classNamesApp(const QString& cls, const QVariant& names) const' \
        "one rule says what counts as the same application"
    assert_contains "$port" 'bool WindowsPort::windowMatchesApp(const QVariant& win, const QVariant& names) const' \
        "and it is reachable from a window, which is what callers have"
    assert_contains "$port" 'name.endsWith(QStringLiteral(".desktop"))' \
        "matching must normalise desktop entry ids against window classes"
    assert_contains "$port" 'name.startsWith(QStringLiteral("steam_app_")) || name == QStringLiteral("steam_proton")' \
        "steam's per-game and proton classes must only ever match themselves"
    assert_contains "$port" 'if (isGameClass(name) || isGameClass(klass))' \
        "the guard has to hold whichever side of the comparison is the game"
    assert_contains "$port" 'containsAtBoundary(name, klass) || containsAtBoundary(klass, name)' \
        "a name may only be part of another at a separator, or unityhub would claim unity"
}

test_the_dock_groups_through_the_same_rule() {
    local dock
    dock="$(cat "$DOCK_MODEL")"

    assert_contains "$dock" 'DesktopPort.windows.classNamesApp' \
        "the dock must not keep a second opinion about what counts as the same app"
    assert_contains "$dock" 'matches:' \
        "the grouping rule must reach the tile builder"
    assert_not_contains "$dock" 'includes(appClass.toLowerCase())' \
        "the hand-rolled class matching must be gone"
}

test_the_dock_offers_show_all_windows() {
    local dock
    dock="$(cat "$DOCK")"

    assert_contains "$dock" 'Visibilities.showAppWindows(root.appNames)' \
        "the dock context menu should open the overview for that application"
    assert_contains "$dock" 'DesktopPort.windows.windowMatchesApp(w, root.appNames)' \
        "the entry should only appear when the application has windows"
    assert_contains "$dock" 'DesktopPort.workspaces.activeId' \
        "the overview opens on the active workspace, so windows elsewhere do not count"
    assert_contains "$dock" 'qsTr("Show all windows")' \
        "the action needs a label"
}

test_the_dock_hides_end_task_for_nexus() {
    local dock
    dock="$(cat "$DOCK")"

    assert_contains "$dock" 'root.isNexus' \
        "the dock context menu should check isNexus for the end task button"
    assert_contains "$dock" 'visible: {' \
        "the end task button should have a visible binding"
}

test_the_dock_can_end_a_task() {
    local dock
    dock="$(cat "$DOCK")"

    # The options-object overload needs Quickshell.Io imported for ProcessContext,
    # which this file does not import; the command array works without it.
    assert_not_contains "$dock" 'execDetached({ command:' \
        "ending a task must not depend on the ProcessContext module import"
    assert_contains "$dock" 'Quickshell.execDetached(["kill", "-15", String(toplevel.pid)])' \
        "ending a task must signal the process directly"
}

run_tests
