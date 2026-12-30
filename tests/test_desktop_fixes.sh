#!/usr/bin/env bash

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DESKTOP="$REPO_ROOT/shell/modules/background/desktopicons"
CLOCK_SRC="$(cat "$DESKTOP/widgets/ClockWidget.qml")"
MEDIA_SRC="$(cat "$DESKTOP/widgets/MediaWidget.qml")"
BG_SRC="$(cat "$REPO_ROOT/shell/modules/background/Background.qml")"
STARTUP_TASK="$REPO_ROOT/shell/services/startuptasks/06-kde-desktop-mode.sh"
STARTUP_TASKS="$REPO_ROOT/shell/scripts/run-startup-tasks.sh"

# LayoutEngine.js is a .pragma library with no Qt dependencies, so node can run it
# directly: each script below runs against it with node's assert.
check_engine_js() { check_js "$1" "$DESKTOP/LayoutEngine.js" Engine "$2"; }

have_node() {
    command -v node >/dev/null 2>&1
}

test_a_smaller_grid_keeps_every_item_when_it_has_room_for_all_of_them() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "fitIntoGrid must pack again when that leaves fewer items outside" '
const spans = { w1: { w: 2, h: 2 } };
const positions = {
    w1: { col: 3, row: 2 }, i0: { col: 5, row: 2 }, i1: { col: 0, row: 4 },
    i2: { col: 1, row: 0 }, i3: { col: 2, row: 1 }, i4: { col: 4, row: 4 },
    i5: { col: 0, row: 3 }, i6: { col: 4, row: 0 }, i7: { col: 1, row: 1 },
};
const out = Engine.fitIntoGrid(positions, 4, 3, spans);
assert.strictEqual(Object.keys(out).length, 9);
for (const key in out) {
    const s = spans[key] || { w: 1, h: 1 };
    assert.ok(Engine.inGrid(out[key], 4, 3, s), key + " is outside the grid");
}
const seen = {};
for (const key in out) {
    const s = spans[key] || { w: 1, h: 1 };
    for (let c = 0; c < s.w; c++)
        for (let r = 0; r < s.h; r++) {
            const id = (out[key].col + c) + "," + (out[key].row + r);
            assert.ok(!seen[id], key + " overlaps " + seen[id]);
            seen[id] = key;
        }
}'
}

test_items_that_already_fit_stay_where_they_are() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "fitIntoGrid must not move items that are inside the grid" '
const positions = { a: { col: 0, row: 0 }, b: { col: 2, row: 1 }, c: { col: 3, row: 2 } };
const out = Engine.fitIntoGrid(positions, 4, 3, {});
assert.deepStrictEqual(out, positions);'
}

test_items_that_cannot_all_fit_are_reduced_to_the_fewest_outside() {
    have_node || { skip_test "node is not installed"; return 0; }
    check_engine_js "fitIntoGrid must never leave more items outside than keeping them in place" '
const positions = {};
for (let i = 0; i < 8; i++)
    positions["i" + i] = { col: i % 4, row: Math.floor(i / 4) * 2 };
const out = Engine.fitIntoGrid(positions, 3, 2, {});
let outside = 0;
for (const key in out)
    if (!Engine.inGrid(out[key], 3, 2, { w: 1, h: 1 }))
        outside++;
assert.strictEqual(outside, 2);'
}

test_clock_content_stays_inside_narrow_sizes() {
    assert_contains "$CLOCK_SRC" 'fontSizeMode: root.wide ? Text.HorizontalFit : Text.Fit' "the time must shrink to fit when stacked above the weather"
    assert_contains "$CLOCK_SRC" 'elide: Text.ElideRight' "the temperature must elide instead of overflowing"
    assert_not_contains "$CLOCK_SRC" 'Layout.maximumWidth: root.width / (root.wide ? 2.4 : 1.2)' "the weather text must follow the layout width"
}

test_media_art_is_kept_while_it_reloads_on_resize() {
    assert_contains "$MEDIA_SRC" 'retainWhileLoading: true' "the cover must stay visible while a new size loads"
}

test_disabled_quickshell_desktop_stops_background_drawing() {
    assert_contains "$BG_SRC" '!Config.background.disableQuickshellDesktop' \
        "the wallpaper loader and background surface must be gated on disableQuickshellDesktop"
}

test_startup_task_reads_disabled_quickshell_desktop_mode() {
    local tmp
    tmp="$(new_tmpdir)"
    mkdir -p "$tmp/config/caelestia" "$tmp/scripts"
    echo '{"background": {"disableQuickshellDesktop": true}}' > "$tmp/config/caelestia/shell.json"
    printf '#!/bin/sh\necho "$1" > "%s/mode"\n' "$tmp" > "$tmp/scripts/sync-kde-wallpaper-layout.sh"
    chmod +x "$tmp/scripts/sync-kde-wallpaper-layout.sh"
    (
        export XDG_CONFIG_HOME="$tmp/config"
        export SCRIPTS_DIR="$tmp/scripts"
        bash "$STARTUP_TASK"
    ) || fail "startup task failed"
    assert_eq "folder" "$(cat "$tmp/mode" 2>/dev/null)" "mode should be folder when disableQuickshellDesktop is true"
}

test_skwd_wall_hook_startup_task_updates_config() {
    local task="$REPO_ROOT/shell/services/startuptasks/08-skwd-wall-hook.sh"
    local tmp; tmp="$(new_tmpdir)"
    mkdir -p "$tmp/config/skwd-wall-v2"
    cat > "$tmp/config/skwd-wall-v2/config.json" <<'EOF'
{
  "postProcessing": [
    {
      "command": "PATH=$HOME/.local/bin:$PATH caelestia-color wallpaper -f %thumb% -a %path%",
      "type": "all"
    }
  ]
}
EOF
    (
        export XDG_CONFIG_HOME="$tmp/config"
        bash "$task"
    ) || fail "skwd-wall-hook startup task failed"

    assert_contains "$(cat "$tmp/config/skwd-wall-v2/config.json")" "SKWD_WALLD=1 PATH=" \
        "post-processing command should have SKWD_WALLD=1 prepended"

    (
        export XDG_CONFIG_HOME="$tmp/config"
        bash "$task"
    ) || fail "skwd-wall-hook startup task failed on second run"
    assert_not_contains "$(cat "$tmp/config/skwd-wall-v2/config.json")" "SKWD_WALLD=1 SKWD_WALLD=1" \
        "should not duplicate SKWD_WALLD=1 on subsequent runs"
}

test_startup_tasks_record_only_what_finished() {
    local tmp rc state
    tmp="$(new_tmpdir)"
    state="$tmp/home/.local/share/caelestia/state/startup_tasks.txt"
    mkdir -p "$tmp/tasks" "$tmp/scripts"
    printf '#!/bin/sh\nexit 0\n' > "$tmp/tasks/01-magic-lamp.sh"
    printf '#!/bin/sh\nexit 3\n' > "$tmp/tasks/02-krohnkite-setup.sh"
    printf '#!/bin/sh\nexit 1\n' > "$tmp/tasks/03-wallpaper-fill.sh"
    (
        export HOME="$tmp/home"
        bash "$STARTUP_TASKS" "$tmp/tasks" "$tmp/scripts"
    ) >/dev/null 2>&1; rc=$?
    assert_status 1 "$rc" "a task asking for a reconfigure should report one"
    assert_eq "$(printf '01-magic-lamp\n02-krohnkite-setup')" "$(cat "$state")" \
        "a task that reports done is recorded and a failing one is left to try again"
    (
        export HOME="$tmp/home"
        bash "$STARTUP_TASKS" "$tmp/tasks" "$tmp/scripts"
    ) >/dev/null 2>&1; rc=$?
    assert_eq "$(printf '01-magic-lamp\n02-krohnkite-setup')" "$(cat "$state")" \
        "a second start does not run the recorded tasks again"
}

test_startup_tasks_register_skwd_wall_hook() {
    assert_contains "$(cat "$STARTUP_TASKS")" '"08-skwd-wall-hook"' \
        "the startup task runner should register 08-skwd-wall-hook in TASKS"
}

test_desktop_grid_and_overlay_use_exclusive_zone_to_prevent_hover_shift() {
    local desktop_icons="$REPO_ROOT/shell/modules/background/DesktopIcons.qml"
    local edit_mode_overlay="$REPO_ROOT/shell/modules/background/EditModeOverlay.qml"

    assert_file_contains "$desktop_icons" 'barItem?.exclusiveZone' \
        "desktop icons grid barZone must reference exclusiveZone instead of visualThickness"
    assert_file_not_contains "$desktop_icons" '?.visualThickness' \
        "desktop icons grid must not read visualThickness which changes on mouse hover"

    assert_file_contains "$edit_mode_overlay" 'barItem?.exclusiveZone' \
        "edit mode overlay barZone must reference exclusiveZone instead of visualThickness"
    assert_file_not_contains "$edit_mode_overlay" '?.visualThickness' \
        "edit mode overlay must not read visualThickness which changes on mouse hover"
}

test_desktop_grid_and_lyrics_clear_screen_border_and_clip_edges() {
    command -v python3 >/dev/null 2>&1 || { skip_test "python3 is not installed"; return 0; }

    python3 - "$REPO_ROOT/shell/modules/background/DesktopIcons.qml" \
        "$REPO_ROOT/shell/modules/background/DesktopLyrics.qml" <<'PY' \
        || fail "DesktopIcons or DesktopLyrics fails border/clip inset checks"
import re
import sys

icons = open(sys.argv[1], encoding="utf-8").read()
lyrics = open(sys.argv[2], encoding="utf-8").read()

if not re.search(r"readonly property int borderZone:.*Config\.border\.thickness", icons):
    sys.exit("DesktopIcons.qml must compute borderZone from Config.border.thickness")

for prop, side in (("marginLeft", "left"), ("marginRight", "right"), ("marginTop", "top"), ("marginBottom", "bottom")):
    m = re.search(rf"readonly property int {prop}: ([^\n]+)", icons)
    if not m or f'barPosition === "{side}" ? barZone : borderZone' not in m.group(1):
        sys.exit(f"DesktopIcons.qml {prop} must fall back to borderZone when bar is not on {side}")

if not re.search(r"readonly property real horizontalPadding:\s*Tokens\.padding\.\w+\s*\*\s*root\.lyricsScale", lyrics):
    sys.exit("DesktopLyrics.qml must define scaled horizontalPadding")

for item_id in ("prevLyricItem", "lyricContainer", "nextLyricItem"):
    m = re.search(rf"id:\s*{item_id}\b([\s\S]{{0,240}})", lyrics)
    if not m or "root.horizontalPadding * 2" not in m.group(1):
        sys.exit(f"DesktopLyrics.qml {item_id} must inset width by root.horizontalPadding * 2 inside fadeContainer")
PY
}

test_toggling_desktop_icons_rebuilds_the_entries() {
    local session="$REPO_ROOT/shell/modules/background/desktopicons/DesktopSession.qml"
    assert_file_contains "$session" 'onIconsEnabledChanged:' \
        "the icon visibility toggle must react to the setting"
    assert_contains "$(sed -n '/onIconsEnabledChanged:/,/^    }/p' "$session")" 'Qt.callLater(root.syncEntries);' \
        "re-enabling desktop icons must repopulate the entries without a shell restart"
}

# The view and the desktop tiles hold the session rather than the other way
# round, so a member the session does not declare reads as undefined at
# runtime. These three checks keep that seam honest: QML cannot reach a child
# object by id through its owner, and the session is a non-visual Scope, so it
# is neither a list of models nor an item to map coordinates against.
test_the_view_only_asks_the_session_for_declared_members() {
    command -v python3 >/dev/null 2>&1 || { skip_test "python3 is not installed"; return 0; }

    python3 - "$REPO_ROOT/shell/modules/background/DesktopIcons.qml" \
        "$REPO_ROOT/shell/modules/background/desktopicons/DesktopSession.qml" <<'PY' \
        || fail "DesktopIcons.qml reads a member DesktopSession.qml does not declare"
import re
import sys

view = open(sys.argv[1], encoding="utf-8").read()
session = open(sys.argv[2], encoding="utf-8").read()
declared = set(re.findall(r"^    (?:readonly )?property\s+(?:alias\s+)?[\w<>.]+ (\w+)", session, re.M))
declared |= set(re.findall(r"^    required property\s+[\w<>.]+ (\w+)", session, re.M))
declared |= set(re.findall(r"^    function (\w+)", session, re.M))
missing = sorted(set(re.findall(r"\bsession\.(\w+)", view)) - declared)
if missing:
    sys.exit("undeclared session member(s): " + ", ".join(missing))
PY
}

test_the_desktop_reads_only_controller_members_the_session_declares() {
    command -v python3 >/dev/null 2>&1 || { skip_test "python3 is not installed"; return 0; }

    python3 - "$REPO_ROOT/shell/modules/background" <<'PY' \
        || fail "a desktop widget reads a controller member DesktopSession.qml does not declare"
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
session = (root / "desktopicons/DesktopSession.qml").read_text(encoding="utf-8")
declared = set(re.findall(r"^    (?:readonly )?property\s+(?:alias\s+)?[\w<>.]+ (\w+)", session, re.M))
declared |= set(re.findall(r"^    required property\s+[\w<>.]+ (\w+)", session, re.M))
declared |= set(re.findall(r"^    function (\w+)", session, re.M))
missing = {}
for path in sorted(root.rglob("*.qml")):
    text = path.read_text(encoding="utf-8")
    for match in re.finditer(r"(?:\bcontroller|\broot\.controller)\??\.(\w+)", text):
        if match.group(1) not in declared:
            missing.setdefault(match.group(1), set()).add(path.name)
if missing:
    sys.exit("; ".join(f"{name} ({', '.join(sorted(files))})" for name, files in sorted(missing.items())))
PY
}

test_the_desktop_controller_is_not_used_as_an_item() {
    command -v python3 >/dev/null 2>&1 || { skip_test "python3 is not installed"; return 0; }

    python3 - "$REPO_ROOT/shell/modules/background" <<'PY' \
        || fail "a desktop file maps against or parents to the session, which is not an Item"
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
patterns = {
    "mapped against as an item": r"map(?:To|From)Item\(\s*(?:root\.)?controller\s*[,)]",
    "used as a parent item": r"(?m)\bparent:\s*(?:root\.)?controller\s*$",
    "read as an item's geometry": r"(?:root\.)?controller\.(?:width|height|x|y|visible)\b",
}
bad = []
for path in sorted(root.rglob("*.qml")):
    text = path.read_text(encoding="utf-8")
    for what, pattern in patterns.items():
        for match in re.finditer(pattern, text):
            line = text.count("\n", 0, match.start()) + 1
            bad.append(f"shell/modules/background/{path.relative_to(root).as_posix()}:{line} {what}: {match.group(0)}")
if bad:
    sys.exit("\n".join(bad))
PY
}

run_tests
