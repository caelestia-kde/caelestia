#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MENU_JS="$REPO_ROOT/shell/services/DockWindowMenu.js"

have_node() {
    command -v node >/dev/null 2>&1
}

test_window_menu_picks_the_preview_or_the_only_window() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "a preview address wins, otherwise the focused or only window" "$MENU_JS" DockWindowMenu '
const tile = {
    toplevels: [
        { address: "a", title: "One", focused: false },
        { address: "b", title: "Two", focused: true }
    ]
};
assert.strictEqual(DockWindowMenu.windowsOf(tile).length, 2);
assert.strictEqual(DockWindowMenu.isGrouped(tile), true);
assert.strictEqual(DockWindowMenu.preferredWindow(tile, "a", tile.toplevels).address, "a");
assert.strictEqual(DockWindowMenu.preferredWindow(tile, "", tile.toplevels).address, "b");
assert.strictEqual(DockWindowMenu.preferredWindow({ toplevels: [{ address: "c", title: "Solo" }] }, "", null).address, "c");
assert.strictEqual(DockWindowMenu.preferredWindow({ toplevels: [] }, "", []), null);
assert.strictEqual(DockWindowMenu.windowTitle({ title: "Notes" }, "App"), "Notes");
assert.strictEqual(DockWindowMenu.windowTitle({ title: "" }, "App"), "App");
'
}

test_window_menu_lists_desktops_and_screens() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "desktop and screen choices mark the window current place" "$MENU_JS" DockWindowMenu '
const win = { address: "a", workspace: { id: 2 }, output: "DP-1", onAllDesktops: false };
const desktops = DockWindowMenu.desktopEntries([
    { index: 1, name: "1" },
    { index: 2, name: "Chat" }
], win);
assert.strictEqual(desktops.length, 3);
assert.strictEqual(desktops[0].current, false);
assert.strictEqual(desktops[1].current, true);
assert.strictEqual(desktops[1].name, "Chat");
assert.strictEqual(desktops[2].id, -2);
assert.strictEqual(desktops[2].current, false);

const all = DockWindowMenu.desktopEntries([{ index: 1, name: "1" }], { onAllDesktops: true, workspace: { id: -1 } });
assert.strictEqual(all[1].current, true);

const unknown = DockWindowMenu.desktopEntries([{ index: 1, name: "1" }], { onAllDesktops: false, workspace: { id: -1 } });
assert.strictEqual(unknown[0].current, false);
assert.strictEqual(unknown[1].current, false);

const screens = DockWindowMenu.screenEntries([{ name: "DP-1" }, { name: "HDMI-A-1" }, { name: "" }], win);
assert.strictEqual(screens.length, 2);
assert.strictEqual(screens[0].current, true);
assert.strictEqual(screens[1].current, false);
'
}

test_live_window_state_overrides_the_tile_snapshot() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "menu actions read the live window when the port still has it" "$MENU_JS" DockWindowMenu '
const tile = { toplevels: [{ address: "a", minimized: false, maximized: false }] };
const live = [{ address: "a", minimized: true, maximized: true, keepAbove: true }];
const win = DockWindowMenu.liveWindow(tile, "a", live);
assert.strictEqual(win.minimized, true);
assert.strictEqual(win.keepAbove, true);
// Live state is unavailable here, so the tile snapshot is used.
assert.strictEqual(DockWindowMenu.liveWindow(tile, "a", null).minimized, false);
assert.strictEqual(DockWindowMenu.liveWindow(tile, "a", undefined).minimized, false);
'
}

test_closed_window_is_not_actionable_in_the_menu() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "a window missing from an available live list has closed" "$MENU_JS" DockWindowMenu '
const tile = {
    toplevels: [
        { address: "a", title: "One", focused: true },
        { address: "b", title: "Two", focused: false }
    ]
};

// Both windows are still open.
const both = [{ address: "a", title: "One" }, { address: "b", title: "Two" }];
assert.strictEqual(DockWindowMenu.liveWindowsOf(tile, both).length, 2);
assert.strictEqual(DockWindowMenu.isGrouped(tile, both), true);

// "a" closes while its menu is open. Only "b" is still live.
const remaining = [{ address: "b", title: "Two live" }];
assert.strictEqual(DockWindowMenu.liveWindow(tile, "a", remaining), null);
assert.strictEqual(DockWindowMenu.preferredWindow(tile, "a", remaining), null);
const offered = DockWindowMenu.liveWindowsOf(tile, remaining);
assert.strictEqual(offered.length, 1);
assert.strictEqual(offered[0].address, "b");
assert.strictEqual(offered[0].title, "Two live");
assert.strictEqual(DockWindowMenu.isGrouped(tile, remaining), false);
// The focused window closed, so the menu falls back to the one still open.
assert.strictEqual(DockWindowMenu.preferredWindow(tile, "", remaining).address, "b");

// An empty live list means every window of the tile has closed.
assert.strictEqual(DockWindowMenu.liveWindow(tile, "a", []), null);
assert.strictEqual(DockWindowMenu.liveWindowsOf(tile, []).length, 0);
assert.strictEqual(DockWindowMenu.preferredWindow(tile, "", []), null);

// Without live state the snapshot is still the best information.
assert.strictEqual(DockWindowMenu.liveWindow(tile, "a", null).address, "a");
assert.strictEqual(DockWindowMenu.liveWindowsOf(tile, undefined).length, 2);
'
}

run_tests
