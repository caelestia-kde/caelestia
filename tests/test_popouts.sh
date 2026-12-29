#!/usr/bin/env bash
# suite: fast
#
# Popouts.js owns two rules no surface should repeat: what kind of surface a popout name
# is, and how the open/close state machine moves from one state to the next. The first
# decides where a popout may open and how the bar and dock treat it; the second decides
# what opening, paging and closing do to the pin a click leaves behind. Both are checked
# here against the module alone, and every kind has to name a popout Content.qml shows.

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
POPOUTS="$REPO_ROOT/shell/modules/bar/popouts/Popouts.js"
CONTENT="$REPO_ROOT/shell/modules/bar/popouts/Content.qml"

have_node() {
    command -v node >/dev/null 2>&1
}

run_popouts() {
    local script="$1" out dir
    dir="$(new_tmpdir)"
    cat > "$dir/run.cjs" <<'NODE'
const fs = require("fs");
const assert = require("assert");

const source = fs.readFileSync(process.env.POPOUTS_FILE, "utf8")
    .replace(/^\.pragma library[^\n]*\n/, "");
const names = [...source.matchAll(/^(?:function|var) (\w+)/gm)].map(match => match[1]);
const Popouts = new Function(source + "\nreturn {" + names.join(",") + "};")();

new Function("assert", "Popouts", "read", process.env.TEST_SCRIPT)(assert, Popouts, path => fs.readFileSync(path, "utf8"));
console.log("ok");
NODE
    out="$(POPOUTS_FILE="$POPOUTS" CONTENT_FILE="$CONTENT" TEST_SCRIPT="$script" node "$dir/run.cjs" 2>&1)"
    [[ "$out" == "ok" ]] || fail_with_output "the popouts harness failed" "$out"
}

test_a_dock_preview_hugs_the_dock() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
for (const name of ["dockhover", "greeter", "activewindow", "appmenu", "github"])
    assert.strictEqual(Popouts.isDockHugging(name), true, name + " is a preview that hugs the dock");
for (const name of ["audio", "network", "trayOverflow", "clipboard", "clock"])
    assert.strictEqual(Popouts.isDockHugging(name), false, name + " is a panel, not a dock preview");
'
}

test_a_dock_panel_popout_names_the_cells_over_the_dock_panel() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
for (const name of ["osiconcontext", "dockcontext", "dockbgcontext", "dockhover"])
    assert.strictEqual(Popouts.isOverDockPanel(name), true, name + " opens over the dock panel");
for (const name of ["appmenu", "github", "trayOverflow", "audio"])
    assert.strictEqual(Popouts.isOverDockPanel(name), false, name + " does not open over the dock panel");
'
}

test_a_dock_menu_is_a_context_menu_over_the_dock() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
for (const name of ["dockcontext", "dockbgcontext", "osiconcontext"])
    assert.strictEqual(Popouts.isDockMenu(name), true, name + " is a menu opened from the dock");
assert.strictEqual(Popouts.isDockMenu("dockhover"), false, "the preview itself is not a menu");
assert.strictEqual(Popouts.isDockMenu("statusiconscontext"), false, "a status icon menu is not the dock menu");
'
}

test_every_dock_menu_also_opens_over_the_dock_panel() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
const menus = Popouts.DOCK_MENU;
assert.ok(menus.length > 0, "the table declares the dock menus");
for (const name of menus)
    assert.strictEqual(Popouts.isOverDockPanel(name), true, name + " is a dock menu, so it opens over the dock panel");
'
}

test_a_plugin_or_tray_popout_has_no_kind_of_its_own() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
for (const name of ["tray-0", "widget.github", ""])
    assert.deepStrictEqual(
        [Popouts.isDockHugging(name), Popouts.isOverDockPanel(name), Popouts.isDockMenu(name)],
        [false, false, false], name + " is not a built-in popout kind");
'
}

test_every_kind_names_a_popout_the_content_table_shows() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
const rows = new Set();
for (const match of read(process.env.CONTENT_FILE).matchAll(/(?:name:\s*"([^"]+)"|(?:settingsRow|contextRow)\("([^"]+)")/g))
    rows.add(match[1] || match[2]);
for (const list of [Popouts.DOCK_HUGGING, Popouts.OVER_DOCK_PANEL, Popouts.DOCK_MENU])
    for (const name of list)
        assert.ok(rows.has(name), name + " is a popout kind but Content.qml has no row for it");
'
}

test_only_an_open_popout_answers_to_its_name() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
assert.strictEqual(Popouts.isOpen({ hasCurrent: true, currentName: "clock", pinned: false }, "clock"), true,
    "the open popout matches its own name");
assert.strictEqual(Popouts.isOpen({ hasCurrent: true, currentName: "clock", pinned: true }, "clockcontext"), false,
    "and not another popout\x27s name");
assert.strictEqual(Popouts.isOpen({ hasCurrent: true, currentName: "clock", pinned: true }, ""), false,
    "nor the empty name");
assert.strictEqual(Popouts.isOpen({ hasCurrent: false, currentName: "clock", pinned: false }, "clock"), false,
    "a closed popout keeps its name but is not open");
'
}

test_a_hover_over_the_popout_it_already_opened_keeps_the_pin() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
assert.deepStrictEqual(
    Popouts.open({ hasCurrent: true, currentName: "github", pinned: true }, "github", false),
    { hasCurrent: true, currentName: "github", pinned: true },
    "re-reporting the popout a click pinned must not unpin it");
assert.deepStrictEqual(
    Popouts.open({ hasCurrent: true, currentName: "github", pinned: false }, "github", false),
    { hasCurrent: true, currentName: "github", pinned: false },
    "and a hover-opened preview stays unpinned");
assert.deepStrictEqual(
    Popouts.open({ hasCurrent: false, currentName: "github", pinned: false }, "github", false),
    { hasCurrent: true, currentName: "github", pinned: false },
    "a closed popout that kept its name is opened fresh, not treated as a re-open");
assert.strictEqual(
    Popouts.open({ hasCurrent: true, currentName: "github", pinned: false }, "github", true).pinned, true,
    "opening it pinned pins it");
'
}

test_a_new_name_gives_up_the_old_pin() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
assert.deepStrictEqual(
    Popouts.open({ hasCurrent: true, currentName: "github", pinned: true }, "githubcontext", false),
    { hasCurrent: true, currentName: "githubcontext", pinned: false },
    "opening another popout unpins the one that was open");
assert.deepStrictEqual(
    Popouts.open({ hasCurrent: true, currentName: "github", pinned: true }, "greeter", true),
    { hasCurrent: true, currentName: "greeter", pinned: true },
    "and a popout opened pinned arrives pinned");
'
}

test_closing_keeps_the_name_of_the_page_that_is_fading_out() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
const closed = Popouts.close({ hasCurrent: true, currentName: "trayOverflow", pinned: true });
assert.deepStrictEqual(closed, { hasCurrent: false, currentName: "trayOverflow", pinned: false },
    "closing clears the open flag and the pin, and keeps the name for the fade");
assert.strictEqual(Popouts.isOpen(closed, "trayOverflow"), false,
    "and the kept name does not make the closed popout the open one");
'
}

test_paging_the_open_popout_clears_the_pin_but_keeps_it_open() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_popouts '
assert.deepStrictEqual(
    Popouts.show({ hasCurrent: true, currentName: "wirelesspassword", pinned: true }, "network"),
    { hasCurrent: true, currentName: "network", pinned: false },
    "paging to another page gives up the pin and leaves the popout open");
assert.deepStrictEqual(
    Popouts.show({ hasCurrent: true, currentName: "network", pinned: true }, "network"),
    { hasCurrent: true, currentName: "network", pinned: true },
    "showing the page that is already showing changes nothing");
assert.strictEqual(
    Popouts.show({ hasCurrent: false, currentName: "wirelesspassword", pinned: false }, "network").hasCurrent, false,
    "paging a closed popout does not open it");
'
}

run_tests
