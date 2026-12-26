#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKSPACE_QML="$REPO_ROOT/shell/modules/bar/components/workspaces/Workspace.qml"

test_the_bite_shaped_material_shapes_are_not_drawn() {
    local qml
    qml="$(cat "$WORKSPACE_QML")"

    local shape
    for shape in Cookie4Sided Cookie6Sided Cookie7Sided Cookie9Sided Cookie12Sided Clover4Leaf Clover8Leaf SoftBurst Ghostish; do
        assert_not_contains "$qml" "MaterialShape.$shape" "a $shape indicator reads as a Pac-Man rather than a workspace"
    done
}

test_the_focused_shape_comes_from_one_pool() {
    local qml
    qml="$(cat "$WORKSPACE_QML")"

    assert_eq "1" "$(printf '%s\n' "$qml" | grep -c 'readonly property list<int> focusShapes: \[')" "the pool of shapes should be defined once"
    assert_eq "2" "$(printf '%s\n' "$qml" | grep -c 'randShape = focusShapes\[Math.floor(Math.random() \* focusShapes.length)\]')" "and drawn from by both the activation and the swipe path"
    assert_contains "$qml" 'wsShape.shape = root.isOccupied ? MaterialShape.Square : MaterialShape.Circle' "while an unfocused workspace keeps the square it occupies and the circle it does not"
}

test_a_workspace_on_another_screen_is_marked_and_dimmed() {
    local qml kwin port
    qml="$(cat "$WORKSPACE_QML")"
    kwin="$(cat "$REPO_ROOT/shell/services/Kwin.qml")"
    port="$(cat "$REPO_ROOT/shell/plugin/src/Caelestia/Port/workspacesport.cpp")"

    assert_contains "$qml" 'readonly property bool onOtherMonitor: !Config.bar.workspaces.perMonitor && DesktopPort.workspaces.workspaceOnOtherScreen(root.ws, root.screenName)' \
        "the shared workspace strip marks a workspace whose active desktop is on another screen"
    assert_contains "$qml" 'root.onOtherMonitor ? root.offMonitorColour' \
        "and dims its indicator"
    assert_contains "$kwin" 'function workspaceOnOtherScreen(wsId: int, screenName: string): bool' \
        "the ownership check remains available through the Kwin facade during the transition"
    assert_contains "$kwin" 'return DesktopPort.workspaces.workspaceOnOtherScreen(wsId, screenName ?? "");' \
        "and delegates to the desktop port"
    assert_contains "$port" 'if (it.key() != screenName && it.value().toInt() == wsId)' \
        "a workspace is on another screen when it is the active one there, not here"
}

test_xwaylandvideobridge_is_filtered_from_kwin_and_workspaces() {
    local kwin workspaces
    kwin="$(cat "$REPO_ROOT/shell/services/Kwin.qml")"
    workspaces="$(cat "$REPO_ROOT/shell/modules/bar/components/workspaces/Workspaces.qml")"

    assert_contains "$kwin" 'function isXwaylandVideoBridge(win: var): bool' \
        "Kwin.qml defines the xwaylandvideobridge helper"
    assert_contains "$kwin" 'readonly property var activeWindow: root.isXwaylandVideoBridge(KWinActiveWindowBridge.activeWindow) ? null : KWinActiveWindowBridge.activeWindow' \
        "activeWindow filters out xwaylandvideobridge"
    assert_contains "$kwin" 'readonly property var lastActiveWindow: root.isXwaylandVideoBridge(KWinActiveWindowBridge.lastActiveWindow) ? null : KWinActiveWindowBridge.lastActiveWindow' \
        "lastActiveWindow filters out xwaylandvideobridge"
    assert_contains "$kwin" 'readonly property var windowList: (KWinActiveWindowBridge.windowList || []).filter(w => !root.isXwaylandVideoBridge(w))' \
        "windowList filters out xwaylandvideobridge"
    assert_contains "$kwin" 'return (KWinActiveWindowBridge.windowsForWorkspace(workspace, includeAll ?? true) || []).filter(w => !root.isXwaylandVideoBridge(w));' \
        "windowsForWorkspace filters out xwaylandvideobridge"
    assert_contains "$kwin" 'if (root.isXwaylandVideoBridge(win))' \
        "isIgnoredWindow treats xwaylandvideobridge as ignored"
    assert_contains "$workspaces" 'if (Kwin.isIgnoredWindow(w))' \
        "Workspaces.qml skips ignored windows when marking workspaces occupied"
}

test_workspaces_are_asked_through_the_desktop_port() {
    local kwin workspaces workspace indicator
    kwin="$(cat "$REPO_ROOT/shell/services/Kwin.qml")"
    workspaces="$(cat "$REPO_ROOT/shell/modules/bar/components/workspaces/Workspaces.qml")"
    workspace="$(cat "$WORKSPACE_QML")"
    indicator="$(cat "$REPO_ROOT/shell/modules/bar/components/workspaces/ActiveIndicator.qml")"

    assert_not_contains "$kwin" 'KWinWorkspaceState.' \
        "Kwin.qml must not reach past the desktop port to the KWin workspace bridge"
    assert_contains "$kwin" 'DesktopPort.workspaces.list' \
        "workspace state must come from the port"
    assert_contains "$kwin" 'DesktopPort.workspaces.activeWorkspaceFor(screenName ?? "")' \
        "per-screen desktop lookups must go through the port"
    assert_contains "$workspaces" 'DesktopPort.workspaces.activeWorkspaceFor(root.screen.name)' \
        "the bar strip must ask the port for its active desktop"
    assert_contains "$workspace" 'DesktopPort.workspaces.workspaceOnOtherScreen(root.ws, root.screenName)' \
        "the per-workspace ownership check must ask the port"
    assert_contains "$indicator" 'DesktopPort.workspaces.swipeOffsetByOutput' \
        "swipe offsets must come from the port"
    assert_not_contains "$workspaces" 'Kwin.dispatch' \
        "workspace actions must not be sent through a compositor dispatch string"
    assert_not_contains "$workspaces" 'onSpecial' \
        "the removed Hyprland special-workspace state must not linger in bindings"
}

run_tests
