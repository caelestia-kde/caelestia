#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OVERLAY_JS="$REPO_ROOT/shell/services/PopoutOverlay.js"

have_node() {
    command -v node >/dev/null 2>&1
}

test_context_names_are_recognized_before_the_menu_loads() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "dock, status, and tray context names count as menus" "$OVERLAY_JS" PopoutOverlay '
assert.equal(PopoutOverlay.isContextName("dockcontext"), true);
assert.equal(PopoutOverlay.isContextName("dockbgcontext"), true);
assert.equal(PopoutOverlay.isContextName("statusiconscontext"), true);
assert.equal(PopoutOverlay.isContextName("osiconcontext"), true);
assert.equal(PopoutOverlay.isContextName("trayicons"), true);
assert.equal(PopoutOverlay.isContextName("keepawakemenu"), true);
assert.equal(PopoutOverlay.isContextName("keepawakeexpiry"), true);
'
}

test_hover_previews_are_not_context_menus() {
    have_node || { skip_test "node is not installed"; return 0; }

    check_js "hover previews and ordinary popouts are not context menus" "$OVERLAY_JS" PopoutOverlay '
assert.equal(PopoutOverlay.isContextName("dockhover"), false);
assert.equal(PopoutOverlay.isContextName("audio"), false);
assert.equal(PopoutOverlay.isContextName("trayOverflow"), false);
assert.equal(PopoutOverlay.isContextName("tray:firefox"), false);
assert.equal(PopoutOverlay.isContextName(""), false);
assert.equal(PopoutOverlay.isContextName(null), false);
'
}

run_tests
