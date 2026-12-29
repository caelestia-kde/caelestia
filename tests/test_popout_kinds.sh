#!/usr/bin/env bash
# suite: fast
#
# What kind of surface a popout name is decides where it may open and how the bar and
# dock treat it. Popouts.js is the one table that answers that, so the bar, the dock and
# the drawers ask a predicate instead of restating a name list. What is checked here is
# that the table says what each kind means and gives an unknown name no kind at all.

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KINDS="$REPO_ROOT/shell/modules/bar/popouts/Popouts.js"

have_node() {
    command -v node >/dev/null 2>&1
}

run_kinds() {
    local script="$1" out dir
    dir="$(new_tmpdir)"
    cat > "$dir/run.cjs" <<'NODE'
const fs = require("fs");
const assert = require("assert");

const source = fs.readFileSync(process.env.KINDS_FILE, "utf8")
    .replace(/^\.pragma library[^\n]*\n/, "");
const names = [...source.matchAll(/^(?:function|var) (\w+)/gm)].map(match => match[1]);
const Kinds = new Function(source + "\nreturn {" + names.join(",") + "};")();

new Function("assert", "Kinds", process.env.TEST_SCRIPT)(assert, Kinds);
console.log("ok");
NODE
    out="$(KINDS_FILE="$KINDS" TEST_SCRIPT="$script" node "$dir/run.cjs" 2>&1)"
    [[ "$out" == "ok" ]] || fail_with_output "the popout kinds harness failed" "$out"
}

test_a_dock_preview_hugs_the_dock() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_kinds '
for (const name of ["dockhover", "greeter", "activewindow", "appmenu", "github"])
    assert.strictEqual(Kinds.isDockHugging(name), true, name + " is a preview that hugs the dock");
for (const name of ["audio", "network", "trayOverflow", "clipboard", "clock"])
    assert.strictEqual(Kinds.isDockHugging(name), false, name + " is a panel, not a dock preview");
'
}

test_a_dock_panel_popout_names_the_cells_over_the_dock_panel() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_kinds '
for (const name of ["osiconcontext", "dockcontext", "dockbgcontext", "dockhover"])
    assert.strictEqual(Kinds.isOverDockPanel(name), true, name + " opens over the dock panel");
for (const name of ["appmenu", "github", "trayOverflow", "audio"])
    assert.strictEqual(Kinds.isOverDockPanel(name), false, name + " does not open over the dock panel");
'
}

test_a_dock_menu_is_a_context_menu_over_the_dock() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_kinds '
for (const name of ["dockcontext", "dockbgcontext", "osiconcontext"])
    assert.strictEqual(Kinds.isDockMenu(name), true, name + " is a menu opened from the dock");
assert.strictEqual(Kinds.isDockMenu("dockhover"), false, "the preview itself is not a menu");
assert.strictEqual(Kinds.isDockMenu("statusiconscontext"), false, "a status icon menu is not the dock menu");
'
}

test_every_dock_menu_also_opens_over_the_dock_panel() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_kinds '
const menus = Kinds.DOCK_MENU;
assert.ok(menus.length > 0, "the table declares the dock menus");
for (const name of menus)
    assert.strictEqual(Kinds.isOverDockPanel(name), true, name + " is a dock menu, so it opens over the dock panel");
'
}

test_a_plugin_or_tray_popout_has_no_kind_of_its_own() {
    have_node || { skip_test "node is not installed"; return 0; }
    run_kinds '
for (const name of ["tray-0", "widget.github", ""])
    assert.deepStrictEqual(
        [Kinds.isDockHugging(name), Kinds.isOverDockPanel(name), Kinds.isDockMenu(name)],
        [false, false, false], name + " is not a built-in popout kind");
'
}

run_tests
