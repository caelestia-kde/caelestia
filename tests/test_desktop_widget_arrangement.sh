#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP="$REPO_ROOT/shell/modules/background"
ICONS="$DESKTOP/DesktopIcons.qml"
SESSION="$DESKTOP/desktopicons/DesktopSession.qml"
ENGINE="$DESKTOP/desktopicons/LayoutEngine.js"
MODEL="$DESKTOP/desktopicons/DesktopModel.js"
ICONS_SRC="$(cat "$ICONS")"
SESSION_SRC="$(cat "$SESSION")"
ENGINE_SRC="$(cat "$ENGINE")"

check_engine_js() { check_js "$1" "$ENGINE" Engine "$2"; }

# Runs DesktopModel.js against the real LayoutEngine.js: both are .pragma
# libraries without Qt, so their functions load into one script with the
# engine's namespace wired up.
check_model_js() {
    local message="$1" script="$2" out
    out="$({
        sed -e '/^\.pragma library$/d' -e '/^\.import /d' "$ENGINE"
        sed -e '/^\.pragma library$/d' -e '/^\.import /d' "$MODEL"
        printf '%s\n' 'const assert = require("assert");' \
            'const Engine = { belongsToScreen, positionsOn, spanOf, occupancy, markRect, orderedKeys, firstFree, nearestFree, compact, sortItems, snapOutOf, planInsert, planMove, inGrid };'
        printf '%s\n' "$script"
    } | node - 2>&1)" || fail_with_output "$message" "$out"
}

have_node() {
    command -v node >/dev/null 2>&1
}

function_body() {
    awk -v name="$2" '
        index($0, "function " name "(") { capture = 1 }
        capture { print }
        capture && /^    \}$/ { exit }
    ' "$1"
}

test_plan_move_never_displaces_immovable_keys() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "planMove must not displace immovable keys when target collides" '
const positions = {
    "w/locked": { col: 2, row: 1 },
    "f/item": { col: 0, row: 0 }
};
const spans = { "w/locked": { w: 2, h: 2 }, "f/item": { w: 1, h: 1 } };
const next = Engine.planMove(positions, ["f/item"], "f/item", { col: 2, row: 1 }, 10, 6, spans, ["w/locked"]);
assert.strictEqual(next["w/locked"].col, 2, "locked widget col must not change");
assert.strictEqual(next["w/locked"].row, 1, "locked widget row must not change");'
}

test_plan_move_immovable_blocks_displaced_items_from_landing_on_it() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "planMove displaced items must not be placed onto immovable items" '
const positions = {
    "w/locked": { col: 1, row: 0 },
    "f/other": { col: 3, row: 0 },
    "f/mover": { col: 0, row: 0 }
};
const spans = { "w/locked": { w: 2, h: 2 }, "f/other": { w: 1, h: 1 }, "f/mover": { w: 1, h: 1 } };
const next = Engine.planMove(positions, ["f/mover"], "f/mover", { col: 3, row: 0 }, 10, 6, spans, ["w/locked"]);
assert.strictEqual(next["w/locked"].col, 1);
assert.strictEqual(next["w/locked"].row, 0);
assert.strictEqual(next["f/mover"].col, 3);
assert.strictEqual(next["f/mover"].row, 0);
const other = next["f/other"];
assert.ok(!(other.col >= 1 && other.col <= 2 && other.row >= 0 && other.row <= 1), "displaced item must not overlap locked widget");
assert.ok(Engine.inGrid(other, 10, 6, { w: 1, h: 1 }), "displaced item must stay in grid");'
}

test_compact_packs_icons_around_obstacles() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "compact must respect obstacles and pack around them" '
const obstacles = {
    "w/clock": { col: 1, row: 0 },
    "w/media": { col: 3, row: 2 }
};
const spans = {
    "w/clock": { w: 2, h: 2 },
    "w/media": { w: 2, h: 2 },
    "i/1": { w: 1, h: 1 }, "i/2": { w: 1, h: 1 }, "i/3": { w: 1, h: 1 },
    "i/4": { w: 1, h: 1 }, "i/5": { w: 1, h: 1 }
};
const keys = ["i/1", "i/2", "i/3", "i/4", "i/5"];
const packed = Engine.compact(keys, 4, spans, obstacles);
assert.strictEqual(Object.keys(packed).length, 5, "compact only returns the packed keys");
for (const k of keys) {
    const p = packed[k];
    assert.ok(!(p.col >= 1 && p.col <= 2 && p.row >= 0 && p.row <= 1), k + " overlaps clock obstacle");
    assert.ok(!(p.col >= 3 && p.col <= 4 && p.row >= 2 && p.row <= 3), k + " overlaps media obstacle");
}'
}

test_plan_insert_with_obstacles_excludes_obstacles_and_preserves_positions() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "planInsert must exclude obstacles from re-packing order" '
const positions = {
    "w/clock": { col: 1, row: 0 },
    "i/1": { col: 0, row: 0 },
    "i/2": { col: 0, row: 1 }
};
const obstacles = { "w/clock": { col: 1, row: 0 } };
const spans = { "w/clock": { w: 2, h: 2 }, "i/1": { w: 1, h: 1 }, "i/2": { w: 1, h: 1 } };
const next = Engine.planInsert(positions, ["i/2"], { col: 1, row: 0 }, 4, spans, obstacles);
assert.ok(!("w/clock" in next), "obstacles must not be returned in planInsert compact result");
assert.ok("i/1" in next && "i/2" in next, "moving and rest items are packed");
for (const k of ["i/1", "i/2"]) {
    const p = next[k];
    assert.ok(!(p.col >= 1 && p.col <= 2 && p.row >= 0 && p.row <= 1), k + " overlaps clock obstacle");
}'
}

test_mark_rect_tolerates_null_or_falsy_pos() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "markRect must not throw when pos is null or undefined" '
const occ = {};
Engine.markRect(occ, null, { w: 1, h: 1 }, "null_pos");
Engine.markRect(occ, undefined, { w: 1, h: 1 }, "undef_pos");
assert.strictEqual(Object.keys(occ).length, 0, "markRect must do nothing on falsy pos");'
}

test_snap_out_of_avoids_occupied_cells_and_handles_spans() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "snapOutOf must snap to nearest free cell outside occupied footprints" '
const pos = { "w/locked": { col: 2, row: 2 } };
const spans = { "w/locked": { w: 2, h: 2 } };
const snapped = Engine.snapOutOf({ col: 2, row: 2 }, { w: 1, h: 1 }, ["w/locked"], pos, spans, 10, 6);
assert.ok(!(snapped.col >= 2 && snapped.col <= 3 && snapped.row >= 2 && snapped.row <= 3), "snapped cell must be outside locked widget");
assert.ok(Engine.inGrid(snapped, 10, 6, { w: 1, h: 1 }), "snapped cell must be inside grid");

const free = Engine.snapOutOf({ col: 0, row: 0 }, { w: 1, h: 1 }, ["w/locked"], pos, spans, 10, 6);
assert.deepStrictEqual(free, { col: 0, row: 0 }, "unoccupied target must remain unchanged");

const empty = Engine.snapOutOf({ col: 2, row: 2 }, { w: 1, h: 1 }, [], pos, spans, 10, 6);
assert.deepStrictEqual(empty, { col: 2, row: 2 }, "empty occupiedKeys must return place unchanged");'
}

test_layout_engine_safely_iterates_own_properties() {
    assert_not_contains "$ENGINE_SRC" 'for (const key in positions)' "for..in on positions risks prototype pollution"
    assert_contains "$ENGINE_SRC" 'for (const key of Object.keys(positions))' "safe Object.keys iteration on positions must be used"
}

test_locked_keys_helper_only_gathers_locked_widgets() {
    assert_contains "$SESSION_SRC" 'function lockedKeys(): var' "lockedKeys helper must be defined"
    local locked_body
    locked_body="$(function_body "$SESSION" lockedKeys)"
    assert_contains "$locked_body" 'isKeyLocked(key)' "lockedKeys must filter with isKeyLocked"
    local is_locked_body
    is_locked_body="$(function_body "$SESSION" isKeyLocked)"
    assert_contains "$is_locked_body" 'isWidgetKey(key) && DesktopLayout.isWidgetLocked(nameOf(key))' \
        "isKeyLocked must only consider widgets and check DesktopLayout"
}

test_land_keeps_a_widget_move_off_the_icons_under_auto_arrange() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "under auto arrange a dragged widget may not land on an icon, and a locked widget stays" '
const out = land({
    base: {
        "w/a": { col: 0, row: 0, screen: "DP-1" },
        "f/x": { col: 1, row: 0, screen: "DP-1" },
        "w/b": { col: 3, row: 2, screen: "DP-1" }
    },
    keys: ["w/a"],
    anchor: "w/a",
    spanKey: "w/a",
    place: { col: 1, row: 0 },
    autoArrange: true,
    cols: 5,
    rows: 4,
    spans: { "w/a": { w: 2, h: 2 }, "w/b": { w: 1, h: 1 } },
    locked: ["w/b"],
    lockedPositions: {
        "w/a": { col: 0, row: 0 },
        "f/x": { col: 1, row: 0 },
        "w/b": { col: 3, row: 2 }
    },
    isWidgetKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out["w/a"], { col: 1, row: 1, screen: "DP-1" }, "the widget steps off the icon cell");
assert.deepStrictEqual(out["w/b"], { col: 3, row: 2, screen: "DP-1" }, "the locked widget stays put");
assert.deepStrictEqual(out["f/x"], { col: 1, row: 0, screen: "DP-1" }, "the icon is not displaced");
assert.ok(Engine.inGrid(out["w/a"], 5, 4, { w: 2, h: 2 }), "the widget stays on the grid");'
}

test_land_packs_icons_around_widgets_under_auto_arrange() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "under auto arrange an icon is packed into the free cells around a widget" '
const out = land({
    base: {
        "w/clock": { col: 1, row: 0, screen: "DP-1" },
        "f/a": { col: 0, row: 0, screen: "DP-1" },
        "f/b": { col: 0, row: 1, screen: "DP-1" }
    },
    keys: ["f/b"],
    anchor: "f/b",
    spanKey: "f/b",
    place: { col: 1, row: 0 },
    autoArrange: true,
    cols: 4,
    rows: 3,
    spans: { "w/clock": { w: 2, h: 2 } },
    locked: [],
    lockedPositions: {},
    isWidgetKey: k => k.startsWith("w/")
});
assert.ok(Engine.inGrid(out["f/b"], 4, 3, { w: 1, h: 1 }), "the icon stays on the grid");
assert.ok(!(out["f/b"].col >= 1 && out["f/b"].col <= 2 && out["f/b"].row >= 0 && out["f/b"].row <= 1),
    "the icon must not land on the widget");
assert.strictEqual(out["f/a"].col, 0, "the other icon is packed beside it");
assert.strictEqual(out["f/a"].row, 0);'
}

test_land_never_lands_an_icon_on_a_locked_widget() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a manual move keeps the locked widget and lands the icon outside its footprint" '
const out = land({
    base: {
        "w/clock": { col: 1, row: 0, screen: "DP-1" },
        "f/a": { col: 0, row: 0, screen: "DP-1" }
    },
    keys: ["f/a"],
    anchor: "f/a",
    spanKey: "f/a",
    place: { col: 1, row: 0 },
    autoArrange: false,
    cols: 4,
    rows: 3,
    spans: { "w/clock": { w: 2, h: 2 } },
    locked: ["w/clock"],
    lockedPositions: {
        "w/clock": { col: 1, row: 0 },
        "f/a": { col: 0, row: 0 }
    },
    isWidgetKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out["w/clock"], { col: 1, row: 0, screen: "DP-1" }, "the locked widget does not move");
const moved = out["f/a"];
assert.ok(!(moved.col >= 1 && moved.col <= 2 && moved.row >= 0 && moved.row <= 1),
    "the icon must not land inside the locked widget");
assert.ok(Engine.inGrid(moved, 4, 3, { w: 1, h: 1 }), "the icon stays on the grid");'
}

test_the_preview_and_the_commit_share_one_landing_plan() {
    local preview_body commit_body
    preview_body="$(function_body "$SESSION" updateDropPreview)"
    commit_body="$(function_body "$SESSION" commitDrop)"
    assert_contains "$preview_body" 'Model.land({' \
        "the drag preview must ask the shared landing plan where the drop goes"
    assert_contains "$commit_body" 'Model.land({' \
        "the drop commit must ask the same landing plan, so the preview cannot drift from it"
}

test_arranged_keeps_widgets_and_packs_icons_around_them() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "arranged must keep widget obstacles and pack the icons into the free cells" '
const spec = {
    isWidgetKey: k => k.startsWith("w/"),
    isGroupKey: k => k.startsWith("g/"),
    labelOf: k => k,
    widgetOf: () => null,
    entryOf: () => null,
    rows: 4,
    spans: { "w/clock": { w: 2, h: 2 } },
    sortKey: ""
};
const next = arranged({
    "w/clock": { col: 1, row: 0, screen: "DP-1" },
    "f/a": { col: 2, row: 1, screen: "DP-1" },
    "f/b": { col: 0, row: 0, screen: "DP-1" }
}, ["f/c"], spec);
assert.deepStrictEqual(next["w/clock"], { col: 1, row: 0, screen: "DP-1" }, "the widget stays where it is");
assert.deepStrictEqual(
    ["f/a", "f/b", "f/c"].map(k => next[k].col + "," + next[k].row).sort(),
    ["0,0", "0,1", "0,2"],
    "the icons pack into the free cells without landing on the widget"
);
assert.deepStrictEqual(Object.keys(next).sort(), ["f/a", "f/b", "f/c", "w/clock"],
    "obstacles stay in the result so samePositions sees the whole key set");
'
}

test_reconcile_walks_only_own_keys_of_the_layout_maps() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "reconcile must ignore keys inherited by the layout maps" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const files = Object.create({ "ghost.txt": { kind: "file" } });
files["a.txt"] = { kind: "file" };
const positions = Object.create({ "f/ghost.txt": { col: 2, row: 2, screen: "DP-1" } });
positions["f/a.txt"] = { col: 1, row: 1, screen: "DP-1" };
const groups = Object.create({ ghost: { name: "Ghost", members: ["a.txt", "b.txt"] } });
const out = reconcile({
    files: files, folderReady: false, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: groups, widgets: {}, positions: positions, renames: {}, placements: {},
    autoArrange: false, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(Object.keys(out.positions).sort(), ["f/a.txt"], "inherited positions must not be copied");
assert.deepStrictEqual(out.entriesKeys, ["f/a.txt"], "inherited files must not be listed");
assert.deepStrictEqual(out.groups, {}, "inherited groups must not be kept");
'
}

test_reconcile_lands_new_items_where_asked() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a wanted placement wins over the first free cell and is consumed" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "a.txt": { kind: "file" }, "b.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: {}, widgets: {},
    positions: { "f/a.txt": { col: 2, row: 2, screen: "DP-1" } },
    renames: {},
    placements: { "b.txt": { col: 1, row: 1 } },
    autoArrange: false, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out.positions, {
    "f/a.txt": { col: 2, row: 2, screen: "DP-1" },
    "f/b.txt": { col: 1, row: 1, screen: "DP-1" }
});
assert.deepStrictEqual(out.consumed, ["b.txt"], "the placement is consumed once the item lands");
assert.deepStrictEqual(out.entriesKeys, ["f/a.txt", "f/b.txt"]);
'
}

test_reconcile_keeps_each_screen_to_its_own_items() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a screen lists only the items assigned to it" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "a.txt": { kind: "file" }, "b.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: false, screenName: "DP-2",
    groups: {}, widgets: {},
    positions: {
        "f/a.txt": { col: 1, row: 1, screen: "DP-2" },
        "f/b.txt": { col: 0, row: 0, screen: "DP-1" }
    },
    renames: {}, placements: {}, autoArrange: false, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out.entriesKeys, ["f/a.txt"], "only the item owned by DP-2 is listed");
assert.deepStrictEqual(Object.keys(out.positions), ["f/a.txt"], "the other screen keeps its position untouched");
'
}

test_reconcile_dissolves_a_group_with_one_member() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a group left with one member hands its cell to that file" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "a.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: { g1: { name: "G", members: ["a.txt"] } }, widgets: {},
    positions: { "g/g1": { col: 3, row: 2, screen: "DP-1" } },
    renames: {}, placements: {}, autoArrange: false, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out.groups, {}, "a one-member group is dissolved");
assert.strictEqual(out.groupsChanged, true, "and the store is told to drop it");
assert.deepStrictEqual(out.positions, { "f/a.txt": { col: 3, row: 2, screen: "DP-1" } },
    "the surviving member inherits the group cell");
'
}

test_reconcile_follows_a_rename() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a pending rename carries the position, the group membership and then clears" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "z.txt": { kind: "file" }, "b.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: { g1: { name: "G", members: ["a.txt", "b.txt"] } }, widgets: {},
    positions: { "g/g1": { col: 1, row: 0, screen: "DP-1" } },
    renames: { "a.txt": "z.txt" },
    placements: {}, autoArrange: false, cols: 4, rows: 3,
    spans: { "g/g1": { w: 2, h: 2 } }, spec,
    isBigKey: k => k.startsWith("w/") || k === "g/g1"
});
assert.deepStrictEqual(out.groups.g1.members, ["z.txt", "b.txt"], "the group follows the renamed file");
assert.deepStrictEqual(out.renames, {}, "the rename is finished once the new name is on disk");
assert.strictEqual(out.renamesChanged, true, "and the session is told to store that");
assert.deepStrictEqual(out.bigKeys, ["g/g1"], "a sized group is listed as a card");
const moved = reconcile({
    files: { "z.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: {}, widgets: {},
    positions: { "f/a.txt": { col: 2, row: 1, screen: "DP-1" } },
    renames: { "a.txt": "z.txt" },
    placements: {}, autoArrange: false, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(moved.positions, { "f/z.txt": { col: 2, row: 1, screen: "DP-1" } },
    "a renamed icon keeps the cell the old name had");
'
}

test_reconcile_defers_new_icons_to_auto_arrange() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "under auto arrange a new icon joins the packed order instead of taking a free cell first" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 3, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "a.txt": { kind: "file" }, "b.txt": { kind: "file" } },
    folderReady: true, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: {}, widgets: {},
    positions: { "f/a.txt": { col: 3, row: 2, screen: "DP-1" } },
    renames: {}, placements: {}, autoArrange: true, cols: 4, rows: 3, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(out.positions, {
    "f/a.txt": { col: 0, row: 0, screen: "DP-1" },
    "f/b.txt": { col: 0, row: 1, screen: "DP-1" }
}, "both icons are packed from the start of the grid");
'
}

test_reconcile_while_listing_waits_leaves_other_screens_alone() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a reconcile before the folder is ready must not take another screen\x27s positions" '
const spec = { isWidgetKey: k => k.startsWith("w/"), isGroupKey: k => k.startsWith("g/"), labelOf: k => k,
    widgetOf: () => null, entryOf: () => null, rows: 4, spans: {}, sortKey: "" };
const out = reconcile({
    files: { "a.txt": { kind: "file" } },
    folderReady: false, iconsEnabled: true, isPrimaryScreen: true, screenName: "DP-1",
    groups: {}, widgets: {},
    positions: {
        "f/a.txt": { col: 0, row: 0, screen: "DP-1" },
        "f/b.txt": { col: 1, row: 0, screen: "DP-2" }
    },
    renames: {}, placements: {}, autoArrange: true, cols: 4, rows: 4, spans: {}, spec,
    isBigKey: k => k.startsWith("w/")
});
assert.deepStrictEqual(Object.keys(out.positions), ["f/a.txt"],
    "DP-2\x27s position is not carried into DP-1\x27s result");
'
}

test_applying_a_screen_result_prunes_only_that_screen() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "the shared map loses this screen\x27s removed keys and keeps every other screen\x27s keys" '
const merged = applyScreen({
    "f/keep.txt": { col: 1, row: 0, screen: "DP-1" },
    "f/deleted.txt": { col: 0, row: 0, screen: "DP-1" },
    "f/other.txt": { col: 2, row: 2, screen: "DP-2" },
    "f/legacy.txt": { col: 3, row: 1 }
}, "DP-1", true, {
    "f/keep.txt": { col: 1, row: 1, screen: "DP-1" },
    "f/new.txt": { col: 0, row: 0, screen: "DP-1" }
});
assert.deepStrictEqual(Object.keys(merged).sort(), ["f/keep.txt", "f/new.txt", "f/other.txt"],
    "a deleted key and a legacy primary key dropped by recycle are removed, DP-2 stays");
assert.deepStrictEqual(merged["f/keep.txt"], { col: 1, row: 1, screen: "DP-1" },
    "the reconciled position replaces the old one");
'
}

test_first_free_stays_inside_the_columns_it_is_given() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "a bounded firstFree must report an overflow instead of a cell stretching past the grid" '
const occ = {};
Engine.markRect(occ, { col: 0, row: 0 }, { w: 2, h: 1 }, "a");
Engine.markRect(occ, { col: 0, row: 1 }, { w: 2, h: 1 }, "b");
const pos = Engine.firstFree(occ, 3, 2, { w: 2, h: 1 });
assert.deepStrictEqual(pos, { col: 3, row: 0 },
    "a two-column item that cannot fit reports overflow rather than starting at column 2 and spilling past column 3");
'
}

test_resize_plan_keeps_locked_widgets_still() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "a resize must not displace a locked widget" '
const spec = { autoArrange: false, isWidgetKey: k => k.startsWith("w/"), lockedKeys: ["w/locked"], rows: 4 };
const current = { "w/locked": { col: 0, row: 0 }, "f/mover": { col: 2, row: 0 } };
const spans = { "w/locked": { w: 2, h: 2 }, "f/mover": { w: 1, h: 1 } };
const out = resizePlan(current, "f/mover", spans, { col: 0, row: 0 }, 4, spec);
assert.deepStrictEqual(out["w/locked"], { col: 0, row: 0 }, "the locked widget keeps its cell");
assert.deepStrictEqual(out["f/mover"], { col: 0, row: 0 }, "the resized card lands where it was dragged");
'
}

test_resize_plan_leaves_the_other_layer_alone_under_auto_arrange() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_model_js "under auto arrange a resize must not re-pack the other layer" '
const spec = { autoArrange: true, isWidgetKey: k => k.startsWith("w/"), lockedKeys: [], rows: 4 };
const widget = { col: 0, row: 0 };
const icon = { col: 2, row: 1 };
const current = {
    "w/widget": widget,
    "f/a": icon,
    "f/b": { col: 3, row: 3 }
};
const spans = { "w/widget": { w: 2, h: 2 }, "f/a": { w: 1, h: 1 }, "f/b": { w: 1, h: 1 } };

const widgetResize = resizePlan(current, "w/widget", spans, { col: 0, row: 0 }, 4, spec);
assert.deepStrictEqual(widgetResize["f/a"], icon, "resizing a widget leaves the icons where they are");
assert.deepStrictEqual(widgetResize["f/b"], { col: 3, row: 3 }, "and the other icon too");
assert.deepStrictEqual(widgetResize["w/widget"], widget, "the widget keeps the cell it was resized in");

const iconResize = resizePlan(current, "f/a", spans, { col: 2, row: 1 }, 4, spec);
assert.deepStrictEqual(Object.keys(iconResize).sort(), ["f/a", "f/b"], "only the icons are re-packed");
for (const key of Object.keys(iconResize)) {
    const cell = iconResize[key];
    assert.ok(!(cell.col < 2 && cell.row < 2), key + " is packed under the widget");
}
'
}

test_desktop_grid_is_aligned_to_margin_and_margin_is_halved() {
    assert_contains "$ICONS_SRC" 'readonly property int baseMargin: Math.round(Tokens.padding.large * 0.5 * root.effectiveScale)' \
        "baseMargin must be halved (0.5 * large token)"
    assert_contains "$ICONS_SRC" 'x: marginLeft' \
        "grid must align directly to marginLeft without centering offset"
    assert_contains "$ICONS_SRC" 'y: marginTop' \
        "grid must align directly to marginTop without centering offset"
    assert_not_contains "$ICONS_SRC" 'x: marginLeft + Math.floor((areaWidth - width) / 2)' \
        "grid must no longer center horizontally"
    assert_not_contains "$ICONS_SRC" 'y: marginTop + Math.floor((areaHeight - height) / 2)' \
        "grid must no longer center vertically"
}

test_the_grid_reaches_the_right_edge_of_its_area() {
    have_node || { skip_test "node is not installed"; return 0; }
    ICONS_FILE="$ICONS" check_js "the last column must end at the area's right edge" "$ENGINE" Engine '
const qmlSrc = fs.readFileSync(process.env.ICONS_FILE, "utf8");
function formula(name) {
    const m = qmlSrc.match(new RegExp("readonly property (?:int|real) " + name + ": ([^\\n]+)"));
    if (!m)
        throw new Error("missing QML property " + name);
    return m[1].trim();
}
function geometry(screenW, screenH, iconSizePref) {
    const eff = Math.max(0.75, Math.min(2.0, 1.0));
    const baseMargin = Math.round(16 * 0.5 * eff);
    const iconSize = Math.round(iconSizePref * eff);
    const areaWidth = screenW - baseMargin * 2;
    const areaHeight = screenH - baseMargin * 2;
    const scope = { Math, DesktopLayout: { iconSize: iconSizePref }, effectiveScale: eff, iconSize,
        gridItem: { areaWidth, areaHeight }, areaWidth, areaHeight };
    const evalP = name => new Function(...Object.keys(scope), "return (" + formula(name) + ");")(...Object.values(scope));
    scope.cellHeight = evalP("cellHeight");
    scope.nominalCellWidth = evalP("nominalCellWidth");
    scope.rows = evalP("rows");
    scope.cols = evalP("cols");
    scope.cellWidth = evalP("cellWidth");
    return { baseMargin, cols: scope.cols, cellWidth: scope.cellWidth, areaWidth };
}
for (const [w, h, s] of [[1695, 1130, 64], [2560, 1440, 64], [3440, 1440, 64], [1366, 768, 64]]) {
    const g = geometry(w, h, s);
    const rightEdge = g.baseMargin + g.cols * g.cellWidth;
    assert.ok(Math.abs(rightEdge - (w - g.baseMargin)) <= 0.01,
        "screen " + w + ": grid right edge " + rightEdge + " must reach " + (w - g.baseMargin) + " (cols " + g.cols + ", cellWidth " + g.cellWidth + ")");
}
'
}
test_refit_keeps_saved_positions_and_preserves_locked_widgets() {
    local refit_body
    refit_body="$(function_body "$SESSION" refit)"
    assert_not_contains "$refit_body" 'DesktopLayout.setPositions' \
        "refit must not destructively overwrite saved DesktopLayout.positions on resolution change"
    assert_contains "$refit_body" 'Engine.fitIntoGrid(current, cols, rows, spans, lockedKeys())' \
        "refit must pass lockedKeys() so locked widgets are preserved"
    assert_contains "$refit_body" 'fittedPositions = samePositions(next, current) ? null : next;' \
        "refit must store temporary fits separately and clear them when returning to the original grid"
    assert_contains "$SESSION_SRC" 'readonly property var displayPositions: previewPositions ?? fittedPositions ?? DesktopLayout.positions' \
        "displayPositions must fall back from previewPositions to fittedPositions to canonical DesktopLayout.positions"
    assert_contains "$SESSION_SRC" 'Engine.occupantAt(visiblePositionsTopLevel()' \
        "cellOccupant must hit-test fitted visual positions when active"
    assert_contains "$ICONS_SRC" 'Engine.keysInRect(session.visiblePositionsTopLevel()' \
        "marquee selection must hit-test fitted visual positions when active"
    assert_contains "$ENGINE_SRC" 'markRect(occ, clampToGrid(p, cols, rows, s), s, key);' \
        "out-of-bounds locked widgets must reserve their clamped visible cells in keepAndPlace"

    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "fitIntoGrid must keep locked widgets at their saved positions and restore cleanly" '
const positions = {
    "w/locked_in": { col: 6, row: 1 },
    "w/locked_out": { col: 18, row: 0 },
    "f/free": { col: 15, row: 0 }
};
const spans = {
    "w/locked_in": { w: 2, h: 2 },
    "w/locked_out": { w: 2, h: 2 },
    "f/free": { w: 1, h: 1 }
};
const fitted = Engine.fitIntoGrid(positions, 10, 6, spans, ["w/locked_in", "w/locked_out"]);
assert.strictEqual(fitted["w/locked_in"].col, 6, "in-bounds locked widget must not move");
assert.strictEqual(fitted["w/locked_in"].row, 1, "in-bounds locked widget must not move");
assert.strictEqual(fitted["w/locked_out"].col, 18, "out-of-bounds locked widget keeps its saved col");
assert.strictEqual(fitted["w/locked_out"].row, 0, "out-of-bounds locked widget keeps its saved row");
assert.ok(Engine.inGrid(fitted["f/free"], 10, 6, { w: 1, h: 1 }), "unlocked item fits inside smaller grid");
const fp = fitted["f/free"];
assert.ok(!(fp.col >= 8 && fp.col <= 9 && fp.row >= 0 && fp.row <= 1),
    "unlocked item must not overlap clamped out-of-bounds locked widget at (8,0,2x2)");
const restored = Engine.fitIntoGrid(positions, 20, 10, spans, ["w/locked_in", "w/locked_out"]);
assert.deepStrictEqual(restored["w/locked_in"], { col: 6, row: 1 });
assert.deepStrictEqual(restored["w/locked_out"], { col: 18, row: 0 });
assert.deepStrictEqual(restored["f/free"], { col: 15, row: 0 });'
}

test_grid_margins_reserve_pinned_sidebar_from_exclusions() {
    assert_contains "$ICONS_SRC" 'readonly property var screenExclusions: Visibilities.exclusionsFor(root.screenData)' \
        "DesktopIcons must reuse Visibilities.exclusionsFor as the single source of truth for sidebar reservation"
    assert_contains "$ICONS_SRC" 'readonly property int sidebarZone: screenExclusions?.reserveSidebar ? Math.round(screenExclusions.sidebarWidth) : 0' \
        "sidebarZone must come from screenExclusions.reserveSidebar and sidebarWidth"
    assert_contains "$ICONS_SRC" 'readonly property int marginLeft: baseMargin + (barPosition === "left" ? barZone : borderZone) + (barPosition === "right" ? sidebarZone : 0)' \
        "marginLeft must reserve sidebarZone when the bar is on the right and borderZone otherwise"
    assert_contains "$ICONS_SRC" 'readonly property int marginRight: baseMargin + (barPosition === "right" ? barZone : borderZone) + (barPosition !== "right" ? sidebarZone : 0)' \
        "marginRight must reserve sidebarZone when the bar is not on the right and borderZone otherwise"
}

test_grid_margins_clear_screen_border_on_non_bar_edges() {
    have_node || { skip_test "node is not installed"; return 0; }
    ICONS_FILE="$ICONS" check_js "grid margins must reserve Config.border.thickness on non-bar edges unless in island mode" "$ENGINE" Engine '
const qmlSrc = fs.readFileSync(process.env.ICONS_FILE, "utf8");
function formula(name) {
    const m = qmlSrc.match(new RegExp("readonly property (?:int|real) " + name + ": ([^\\n]+)"));
    if (!m)
        throw new Error("missing QML property " + name);
    return m[1].trim();
}
function evalMargins({ barPosition = "bottom", barEnabled = true, isIsland = false, persistent = true, exclusiveZone = 50, borderThickness = 10, sidebarZone = 0, effectiveScale = 0.92 }) {
    const scope = {
        Math,
        root: { effectiveScale },
        Tokens: { padding: { small: 8, large: 16 }, sizes: { bar: { innerWidth: 40 } } },
        Config: { border: { thickness: borderThickness } },
        barConfig: { islands: isIsland, persistent },
        barItem: barEnabled ? { isIsland, exclusiveZone } : null,
        barEnabled,
        barPosition,
        sidebarZone,
    };
    const evalP = name => new Function(...Object.keys(scope), "return (" + formula(name) + ");")(...Object.values(scope));
    scope.borderZone = evalP("borderZone");
    scope.barZone = evalP("barZone");
    scope.baseMargin = evalP("baseMargin");
    return {
        borderZone: scope.borderZone,
        baseMargin: scope.baseMargin,
        left: evalP("marginLeft"),
        right: evalP("marginRight"),
        top: evalP("marginTop"),
        bottom: evalP("marginBottom"),
    };
}

const bottom = evalMargins({ barPosition: "bottom", borderThickness: 10, exclusiveZone: 50 });
assert.strictEqual(bottom.left, bottom.baseMargin + 10, "left edge must clear the 10px border when bar is at bottom");
assert.strictEqual(bottom.right, bottom.baseMargin + 10, "right edge must clear the 10px border when bar is at bottom");
assert.strictEqual(bottom.top, bottom.baseMargin + 10, "top edge must clear the 10px border when bar is at bottom");
assert.strictEqual(bottom.bottom, bottom.baseMargin + 50, "bottom edge must reserve barZone");

const island = evalMargins({ barPosition: "bottom", isIsland: true, borderThickness: 10, exclusiveZone: 50 });
assert.strictEqual(island.borderZone, 0, "island mode has no screen frame border");
assert.strictEqual(island.left, island.baseMargin, "left edge uses baseMargin in island mode");
assert.strictEqual(island.top, island.baseMargin, "top edge uses baseMargin in island mode");

const disabledBar = evalMargins({ barPosition: "left", barEnabled: false, borderThickness: 10 });
assert.strictEqual(disabledBar.left, disabledBar.baseMargin + 10, "disabled non-island bar edge still clears border");

const rightBarSidebar = evalMargins({ barPosition: "right", borderThickness: 10, exclusiveZone: 50, sidebarZone: 430 });
assert.strictEqual(rightBarSidebar.left, rightBarSidebar.baseMargin + 10 + 430, "right-bar sidebar reserves border + sidebar on left");
assert.strictEqual(rightBarSidebar.right, rightBarSidebar.baseMargin + 50, "right-bar reserves barZone on right");
'
}

run_tests
