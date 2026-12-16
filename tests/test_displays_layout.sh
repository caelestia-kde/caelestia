#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVICE="$REPO_ROOT/shell/services/Displays.qml"

test_the_display_layout_helpers_have_the_names_the_page_calls() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'function outputGeometry(output: var): var' \
        "the drag preview asks for a logical rectangle"
    assert_contains "$service" 'function displayMeta(output: var): var' \
        "one place holds the EDID report for a connector"
    assert_contains "$service" 'function displayManufacturer(output: var): string' "the manufacturer name"
    assert_contains "$service" 'function displayManufacturerCode(output: var): string' "its PNP code"
    assert_contains "$service" 'function displayModel(output: var): string' "the model name"
    assert_contains "$service" 'function displayName(output: var): string' "the concise identity"
    assert_contains "$service" 'function displayIndex(output: var): int' "the 1-based screen number"
    assert_contains "$service" 'function isPrimary(output: var): bool' "the primary marker"
    assert_contains "$service" 'function setPosition(name: string, x: int, y: int): void' "dragging a screen"
    assert_contains "$service" 'function makePrimary(name: string): void' "making a screen primary"
    assert_contains "$service" 'function hasMirroring(): bool' "whether screens are mirrored"
    assert_contains "$service" 'function multipleMode(): string' "the current multi-screen mode"
    assert_contains "$service" 'function setMultipleMode(name: string, mode: string): void' \
        "and changing it"
    assert_contains "$service" 'function multipleModeOptions(): var' \
        "the multi-screen menu entries live with the service"
    assert_contains "$service" 'function multipleModeValue(): string' \
        "and so does the value the menu is pointed at"
    assert_contains "$service" 'function applyMultipleModeValue(value: string): void' \
        "plus applying one for another caller"
    assert_contains "$service" 'signal displayConnected()' \
        "a plugged-in display can be announced"
}

test_the_edid_identity_comes_from_the_panel_report() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'return root.panels[output?.name] ?? ({});' \
        "a connector with no report gets an empty object, not null"
    assert_contains "$service" 'root.displayMeta(output).manufacturer ?? ""' \
        "the full manufacturer name, when the panel has one"
    assert_contains "$service" 'root.displayMeta(output).manufacturerCode ?? ""' \
        "the PNP code, when the panel has one"
    assert_contains "$service" 'root.displayMeta(output).model ?? ""' \
        "the model name, when the panel has one"
    assert_contains "$service" 'return qsTr("Built-in screen");' \
        "the panel inside a laptop gets KDE's built-in name"
    assert_contains "$service" 'return `${manufacturer} ${model}`;' \
        "an external monitor combines its manufacturer and model"
    assert_contains "$service" 'return model || manufacturer || output?.name || "";' \
        "and the name falls back through model, manufacturer, and connector"
    assert_contains "$service" 'return root.displayOutputs().findIndex(candidate => candidate.name === output.name) + 1;' \
        "the index follows the numbered display order"
    assert_contains "$service" 'function primaryOutput(): var' \
        "the primary is found among the enabled outputs"
    assert_contains "$service" 'return primary !== null && output?.name === primary.name;' \
        "so a switched-off connector keeping priority one is not mistaken for it"
}

test_the_arrangement_commands_map_onto_the_kscreen_cli() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'root.apply([`output.${name}.position.${x},${y}`]);' \
        "a drag moves the output in one command"
    assert_contains "$service" 'root.apply([`output.${name}.primary`]);' \
        "making a screen primary is its own command"
    assert_contains "$service" 'if (mode !== "only" && mode !== "extend" && mode !== "duplicate")' \
        "unknown multiple-screen modes are ignored"
    assert_contains "$service" 'settings.push(`output.${name}.enable`, `output.${name}.mirror.none`);' \
        "the chosen screen is enabled without mirroring"
    assert_contains "$service" 'settings.push(`output.${output.name}.disable`);' \
        "only-mode disables every other screen"
    assert_contains "$service" 'settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.none`);' \
        "extend enables every screen without mirroring"
    assert_contains "$service" 'settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.${name}`);' \
        "duplicate mirrors every other screen onto the chosen one"
    assert_contains "$service" 'root.apply(settings);' \
        "the whole arrangement is applied atomically"
}

test_mirroring_and_multiple_mode_read_the_kscreen_fields() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'root.enabled.some(output => (output.replicationSource ?? 0) !== 0 || (output.clones ?? []).length > 0)' \
        "mirroring is a nonzero replication source or a non-empty clones list"
    assert_contains "$service" 'if (root.connected.length > 1 && root.enabled.length <= 1)' \
        "only-mode is when several screens are connected and at most one is on"
    assert_contains "$service" 'return "only";' "which the page calls only"
    assert_contains "$service" 'if (root.hasMirroring())' "mirroring is checked after only-mode"
    assert_contains "$service" 'return "duplicate";' "and the mode is duplicate"
    assert_contains "$service" 'return "extend";' "otherwise the screens extend the desktop"
}

test_the_revert_layout_restores_position_mirroring_and_primary() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'const pos = root.positionFor(output);' \
        "the saved layout reads where each enabled screen sat"
    assert_contains "$service" 'if (pos)' \
        "and only records a position KScreen actually gave"
    assert_contains "$service" 'settings.push(`output.${output.name}.position.${pos.x},${pos.y}`);' \
        "with the position for every enabled screen"
    assert_contains "$service" 'const mirrorSource = root.mirrorSourceName(output);' \
        "and resolves the mirror source from the output ids"
    assert_contains "$service" 'settings.push(`output.${output.name}.mirror.${mirrorSource || "none"}`);' \
        "spelling it as mirror.none or the source screen's name"
    assert_contains "$service" 'if (root.isPrimary(output))' \
        "the primary screen is restored too"
    assert_contains "$service" 'settings.push(`output.${output.name}.primary`);' \
        "with the command that makes it primary"
    assert_contains "$service" 'const previous = root.previousLayout.slice();' \
        "the previous layout is copied before the QML list property is cleared"
    assert_not_contains "$service" 'const previous = root.previousLayout;' \
        "because clearing the property would empty that snapshot and abort the revert"
    assert_contains "$service" 'if (!output.enabled)' "and a disabled screen still stops at disable"
    assert_contains "$service" 'const sourceId = output?.replicationSource ?? 0;' \
        "replicationSource is an output id, not a name"
    assert_contains "$service" 'String(candidate.id) === String(sourceId)' \
        "the id is looked up among the outputs"
    assert_contains "$service" '.some(id => String(id) === String(output?.id))' \
        "and the clones list names the same relationship from the other side"
    assert_not_contains "$service" '`output.${output.name}.mirror.${output.replicationSource}`' \
        "the numeric id must never be pasted into the mirror command"
}

test_output_geometry_matches_the_logical_layout() {
    check_qml_function "the drag rectangle follows the current mode, rotation and scale" "$SERVICE" outputGeometry '
globalThis.root = {
    modesFor: output => (output?.modes ?? []).slice()
};
const geometry = globalThis.outputGeometry;
assert.deepStrictEqual(
    geometry({
        currentModeId: "2",
        modes: [
            { id: "1", size: { width: 3840, height: 2160 } },
            { id: "2", size: { width: 2560, height: 1440 } }
        ],
        rotation: 1,
        scale: 2,
        pos: { x: 1920, y: 0 }
    }),
    { x: 1920, y: 0, width: 1280, height: 720 });
assert.deepStrictEqual(
    geometry({
        currentModeId: "1",
        modes: [{ id: "1", size: { width: 2560, height: 1440 } }],
        rotation: 2,
        scale: 1,
        pos: { x: 0, y: 0 }
    }),
    { x: 0, y: 0, width: 1440, height: 2560 });
assert.deepStrictEqual(
    geometry({
        currentModeId: "1",
        modes: [{ id: "1", size: { width: 2560, height: 1440 } }],
        rotation: 8,
        scale: 2,
        pos: { x: 0, y: 0 }
    }),
    { x: 0, y: 0, width: 720, height: 1280 });
assert.deepStrictEqual(
    geometry({
        currentModeId: "1",
        modes: [{ id: "1", size: { width: 3840, height: 2160 } }],
        rotation: 4,
        scale: 1.5,
        pos: { x: 0, y: 0 }
    }),
    { x: 0, y: 0, width: 2560, height: 1440 });
assert.deepStrictEqual(
    geometry({
        currentModeId: "99",
        modes: [{ id: "1", size: { width: 3840, height: 2160 } }],
        size: { width: 1920, height: 1080 },
        rotation: 1,
        scale: 1,
        pos: { x: -1920, y: 0 }
    }),
    { x: -1920, y: 0, width: 1920, height: 1080 });
assert.deepStrictEqual(geometry({}), { x: 0, y: 0, width: 1, height: 1 });
assert.deepStrictEqual(
    geometry({ size: { width: 10, height: 10 }, rotation: 1, scale: 100 }),
    { x: 0, y: 0, width: 1, height: 1 });
'
}

test_display_name_and_index_fall_back_through_the_connector() {
    check_qml_function "a built-in panel is called a built-in screen" "$SERVICE" displayName '
globalThis.qsTr = text => text;
globalThis.root = {
    displayManufacturer: () => "Tianma Microelectronics Ltd.",
    displayModel: () => "TL160MDMP01"
};
assert.strictEqual(globalThis.displayName({ name: "eDP-1", type: 7 }), "Built-in screen");
assert.strictEqual(globalThis.displayName({ name: "DP-1", type: 7 }), "Built-in screen");
assert.strictEqual(globalThis.displayName({ name: "eDP-1", type: 0 }), "Built-in screen");
'
    check_qml_function "an external monitor is named by manufacturer and model" "$SERVICE" displayName '
globalThis.qsTr = text => text;
globalThis.root = {
    displayManufacturer: () => "Xiaomi Corporation",
    displayModel: () => "Mi Monitor"
};
assert.strictEqual(globalThis.displayName({ name: "DP-1" }), "Xiaomi Corporation Mi Monitor");
root.displayModel = () => "";
assert.strictEqual(globalThis.displayName({ name: "DP-1" }), "Xiaomi Corporation");
root.displayManufacturer = () => "";
root.displayModel = () => "U2720Q";
assert.strictEqual(globalThis.displayName({ name: "DP-1" }), "U2720Q");
root.displayModel = () => "";
assert.strictEqual(globalThis.displayName({ name: "DP-1" }), "DP-1");
assert.strictEqual(globalThis.displayName(null), "");
'
    check_qml_function "enabled screens lead the numbered order" "$SERVICE" displayOutputs '
globalThis.root = {
    connected: [
        { name: "DP-1", enabled: false, priority: 1 },
        { name: "eDP-1", enabled: true, priority: 2 },
        { name: "HDMI-1", enabled: true, priority: 1 }
    ]
};
assert.deepStrictEqual(globalThis.displayOutputs().map(output => output.name), [
    "HDMI-1",
    "eDP-1",
    "DP-1"
]);
'
    check_qml_function "the screen number follows that numbered order" "$SERVICE" displayIndex '
globalThis.root = {
    displayOutputs: () => [{ name: "DP-1" }, { name: "HDMI-1" }]
};
assert.strictEqual(globalThis.displayIndex({ name: "DP-1" }), 1);
assert.strictEqual(globalThis.displayIndex({ name: "HDMI-1" }), 2);
assert.strictEqual(globalThis.displayIndex({ name: "DP-3" }), 0);
assert.strictEqual(globalThis.displayIndex(null), 0);
'
    check_qml_function "the primary is the first enabled screen with the lowest priority" "$SERVICE" primaryOutput '
globalThis.root = {
    enabled: [
        { name: "DP-1", priority: 2 },
        { name: "eDP-1", priority: 1 }
    ]
};
assert.strictEqual(globalThis.primaryOutput().name, "eDP-1");
root.enabled = [
    { name: "DP-1", priority: 1 },
    { name: "eDP-1", priority: 1 }
];
assert.strictEqual(globalThis.primaryOutput().name, "DP-1");
root.enabled = [];
assert.strictEqual(globalThis.primaryOutput(), null);
'
    check_qml_function "a disabled output is never called primary" "$SERVICE" isPrimary '
globalThis.root = {
    primaryOutput: () => ({ name: "eDP-1" })
};
assert.strictEqual(globalThis.isPrimary({ name: "eDP-1" }), true);
assert.strictEqual(globalThis.isPrimary({ name: "DP-1" }), false);
root.primaryOutput = () => null;
assert.strictEqual(globalThis.isPrimary({ name: "eDP-1" }), false);
assert.strictEqual(globalThis.isPrimary(null), false);
'
}

test_the_panel_report_is_read_for_all_three_identity_fields() {
    check_qml_function "each EDID field comes from that connector's report" "$SERVICE" displayMeta '
globalThis.root = {
    panels: {
        "DP-1": { manufacturer: "Dell Inc.", manufacturerCode: "DEL", model: "U2720Q" }
    }
};
assert.deepStrictEqual(globalThis.displayMeta({ name: "DP-1" }), root.panels["DP-1"]);
assert.deepStrictEqual(globalThis.displayMeta({ name: "HDMI-1" }), {});
assert.deepStrictEqual(globalThis.displayMeta(null), {});
'
    check_qml_function "the manufacturer falls back to empty" "$SERVICE" displayManufacturer '
globalThis.root = {
    displayMeta: output => output?.name === "DP-1"
        ? { manufacturer: "Dell Inc." }
        : {}
};
assert.strictEqual(globalThis.displayManufacturer({ name: "DP-1" }), "Dell Inc.");
assert.strictEqual(globalThis.displayManufacturer({ name: "DP-2" }), "");
assert.strictEqual(globalThis.displayManufacturer(null), "");
'
    check_qml_function "the PNP code falls back to empty" "$SERVICE" displayManufacturerCode '
globalThis.root = {
    displayMeta: output => output?.name === "DP-1"
        ? { manufacturerCode: "DEL" }
        : {}
};
assert.strictEqual(globalThis.displayManufacturerCode({ name: "DP-1" }), "DEL");
assert.strictEqual(globalThis.displayManufacturerCode({ name: "DP-2" }), "");
assert.strictEqual(globalThis.displayManufacturerCode(null), "");
'
    check_qml_function "the model falls back to empty" "$SERVICE" displayModel '
globalThis.root = {
    displayMeta: output => output?.name === "DP-1"
        ? { model: "U2720Q" }
        : {}
};
assert.strictEqual(globalThis.displayModel({ name: "DP-1" }), "U2720Q");
assert.strictEqual(globalThis.displayModel({ name: "DP-2" }), "");
assert.strictEqual(globalThis.displayModel(null), "");
'
}

test_positions_and_primaries_are_applied_through_the_service() {
    check_qml_function "dragging sends one position command" "$SERVICE" setPosition '
const calls = [];
globalThis.root = { apply: settings => calls.push(settings) };
globalThis.setPosition("DP-2", -1920, 0);
globalThis.setPosition("DP-1", 0, 1440);
assert.deepStrictEqual(calls, [
    ["output.DP-2.position.-1920,0"],
    ["output.DP-1.position.0,1440"]
]);
'
    check_qml_function "making a screen primary sends the primary command" "$SERVICE" makePrimary '
const calls = [];
globalThis.root = { apply: settings => calls.push(settings) };
globalThis.makePrimary("DP-2");
assert.deepStrictEqual(calls, [["output.DP-2.primary"]]);
'
    check_qml_function "an unknown multiple mode sends nothing" "$SERVICE" setMultipleMode '
const calls = [];
globalThis.root = {
    connected: [{ name: "DP-1" }, { name: "DP-2" }],
    apply: settings => calls.push(settings)
};
globalThis.setMultipleMode("DP-1", "bogus");
assert.deepStrictEqual(calls, []);
'
}

test_multiple_mode_builds_one_atomic_arrangement() {
    check_qml_function "only enables the chosen screen and disables the rest" "$SERVICE" setMultipleMode '
const calls = [];
globalThis.root = {
    connected: [{ name: "DP-1" }, { name: "DP-2" }, { name: "HDMI-1" }],
    apply: settings => calls.push(settings)
};
globalThis.setMultipleMode("DP-1", "only");
assert.deepStrictEqual(calls.pop(), [
    "output.DP-1.enable",
    "output.DP-1.mirror.none",
    "output.DP-2.disable",
    "output.HDMI-1.disable"
]);
'
    check_qml_function "extend enables every connected screen without mirroring" "$SERVICE" setMultipleMode '
const calls = [];
globalThis.root = {
    connected: [{ name: "DP-1" }, { name: "DP-2" }],
    apply: settings => calls.push(settings)
};
globalThis.setMultipleMode("DP-1", "extend");
assert.deepStrictEqual(calls.pop(), [
    "output.DP-1.enable",
    "output.DP-1.mirror.none",
    "output.DP-2.enable",
    "output.DP-2.mirror.none"
]);
'
    check_qml_function "duplicate mirrors every other screen onto the chosen one" "$SERVICE" setMultipleMode '
const calls = [];
globalThis.root = {
    connected: [{ name: "DP-1" }, { name: "DP-2" }, { name: "HDMI-1" }],
    apply: settings => calls.push(settings)
};
globalThis.setMultipleMode("DP-1", "duplicate");
assert.deepStrictEqual(calls.pop(), [
    "output.DP-1.enable",
    "output.DP-1.mirror.none",
    "output.DP-2.enable",
    "output.DP-2.mirror.DP-1",
    "output.HDMI-1.enable",
    "output.HDMI-1.mirror.DP-1"
]);
'
}

test_mirroring_and_mode_are_computed_from_the_outputs() {
    check_qml_function "a mirroring output, by source or clones, counts" "$SERVICE" hasMirroring '
globalThis.root = { enabled: [] };
assert.strictEqual(globalThis.hasMirroring(), false);
root.enabled = [{ replicationSource: 0, clones: [] }];
assert.strictEqual(globalThis.hasMirroring(), false);
root.enabled = [{ replicationSource: 2, clones: [] }];
assert.strictEqual(globalThis.hasMirroring(), true);
root.enabled = [{ replicationSource: 0, clones: [2] }];
assert.strictEqual(globalThis.hasMirroring(), true);
root.enabled = [
    { replicationSource: 0, clones: [] },
    { replicationSource: 1, clones: [] }
];
assert.strictEqual(globalThis.hasMirroring(), true);
'
    check_qml_function "the multi-screen mode follows connected, enabled and mirroring" "$SERVICE" multipleMode '
const a = { name: "DP-1" };
const b = { name: "DP-2" };
globalThis.root = {
    connected: [a, b],
    enabled: [a],
    hasMirroring: () => false
};
assert.strictEqual(globalThis.multipleMode(), "only");
root.enabled = [];
assert.strictEqual(globalThis.multipleMode(), "only");
root.enabled = [a, b];
root.hasMirroring = () => true;
assert.strictEqual(globalThis.multipleMode(), "duplicate");
root.hasMirroring = () => false;
assert.strictEqual(globalThis.multipleMode(), "extend");
root.connected = [a];
root.enabled = [a];
assert.strictEqual(globalThis.multipleMode(), "extend");
'
}

test_multiple_mode_options_and_values_are_shared() {
    check_qml_function "the shared options list extend, duplicate and each screen in numbered order" "$SERVICE" multipleModeOptions '
globalThis.qsTr = text => {
    const result = new String(text);
    result.arg = value => String(text).replace("%1", String(value));
    return result;
};
globalThis.root = {
    displayOutputs: () => [{ name: "eDP-1" }, { name: "DP-1" }],
    displayIndex: output => output.name === "eDP-1" ? 1 : 2,
    displayName: output => output.name === "eDP-1" ? "Built-in screen" : "Dell Inc. U2720Q"
};
const options = globalThis.multipleModeOptions();
assert.deepStrictEqual(options.map(option => option.value), [
    "extend",
    "duplicate",
    "only:eDP-1",
    "only:DP-1"
]);
assert.strictEqual(String(options[0].text), "Extend");
assert.strictEqual(String(options[0].icon), "splitscreen_landscape");
assert.strictEqual(String(options[0].description), "Use all connected displays");
assert.strictEqual(String(options[1].text), "Duplicate");
assert.strictEqual(String(options[1].icon), "tv_displays");
assert.strictEqual(String(options[1].description), "Show the same picture on every display");
assert.strictEqual(String(options[2].text), "Only display 1");
assert.strictEqual(String(options[2].icon), "monitor");
assert.strictEqual(String(options[2].iconText), "1");
assert.strictEqual(String(options[2].description), "Built-in screen");
assert.strictEqual(String(options[3].text), "Only display 2");
assert.strictEqual(String(options[3].icon), "monitor");
assert.strictEqual(String(options[3].iconText), "2");
assert.strictEqual(String(options[3].description), "Dell Inc. U2720Q");
'
    check_qml_function "the active menu value names the only screen, or falls back to the mode" "$SERVICE" multipleModeValue '
globalThis.root = {
    multipleMode: () => "only",
    enabled: [{ name: "DP-1" }, { name: "DP-2" }]
};
assert.strictEqual(globalThis.multipleModeValue(), "only:DP-1");
root.enabled = [];
assert.strictEqual(globalThis.multipleModeValue(), "only");
root.multipleMode = () => "duplicate";
assert.strictEqual(globalThis.multipleModeValue(), "duplicate");
root.multipleMode = () => "extend";
assert.strictEqual(globalThis.multipleModeValue(), "extend");
'
    check_qml_function "applying a value picks the only screen or the primary source" "$SERVICE" applyMultipleModeValue '
const calls = [];
globalThis.root = {
    primaryOutput: () => null,
    enabled: [],
    connected: [],
    setMultipleMode: (name, mode) => calls.push([name, mode])
};
globalThis.applyMultipleModeValue("only:DP-2");
assert.deepStrictEqual(calls.pop(), ["DP-2", "only"]);
globalThis.applyMultipleModeValue("extend");
assert.deepStrictEqual(calls.pop(), ["", "extend"]);
root.primaryOutput = () => ({ name: "DP-1" });
globalThis.applyMultipleModeValue("duplicate");
assert.deepStrictEqual(calls.pop(), ["DP-1", "duplicate"]);
root.primaryOutput = () => null;
root.enabled = [{ name: "eDP-1" }];
globalThis.applyMultipleModeValue("extend");
assert.deepStrictEqual(calls.pop(), ["eDP-1", "extend"]);
root.enabled = [];
root.connected = [{ name: "DP-1" }];
globalThis.applyMultipleModeValue("extend");
assert.deepStrictEqual(calls.pop(), ["DP-1", "extend"]);
'
}

test_a_new_display_is_announced_after_the_baseline() {
    local service
    service="$(cat "$SERVICE")"

    assert_contains "$service" 'property bool initialized: false' \
        "the first read is a baseline rather than a hotplug"
    assert_contains "$service" 'root.trackConnectedOutputs();' \
        "only a successful read checks for a newly connected screen"

    check_qml_function "the first read with connected outputs establishes the baseline silently" "$SERVICE" trackConnectedOutputs '
let emitted = 0;
globalThis.root = {
    initialized: false,
    previousConnected: [],
    connected: [],
    displayConnected: () => emitted++
};
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 0);
assert.strictEqual(root.initialized, false);
root.connected = [{ name: "eDP-1" }];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 0);
assert.strictEqual(root.initialized, true);
assert.deepStrictEqual(root.previousConnected, ["eDP-1"]);
'
    check_qml_function "only a new name beside another screen emits" "$SERVICE" trackConnectedOutputs '
let emitted = 0;
globalThis.root = {
    initialized: true,
    previousConnected: ["eDP-1", "DP-1"],
    connected: [{ name: "eDP-1" }, { name: "DP-1" }],
    displayConnected: () => emitted++
};
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 0);

// A reorder is a layout change, not a new screen.
root.connected = [{ name: "DP-1" }, { name: "eDP-1" }];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 0);

// Another screen appears beside them.
root.connected = [{ name: "DP-1" }, { name: "eDP-1" }, { name: "HDMI-1" }];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 1);
assert.deepStrictEqual(root.previousConnected, ["DP-1", "eDP-1", "HDMI-1"]);

// Everything unplugged: an empty read never emits.
root.connected = [];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 1);

// One screen coming back is not a multi-display hotplug.
root.connected = [{ name: "HDMI-1" }];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 1);

// The second one coming back is.
root.connected = [{ name: "HDMI-1" }, { name: "DP-1" }];
globalThis.trackConnectedOutputs();
assert.strictEqual(emitted, 2);
'
}

test_the_layout_restores_the_arrangement_it_replaced() {
    local tmp service_js
    tmp="$(new_tmpdir)"
    service_js="$tmp/Displays.qml"
    # The helper strips the simple annotations; the list return type is stripped here.
    sed 's/: list<string>//g' "$SERVICE" > "$service_js"

    check_qml_function "position, mirroring, primary and the existing settings all come back" "$service_js" layoutSettings '
globalThis.root = {
    connected: [
        {
            name: "DP-1", enabled: true, currentModeId: "1", scale: 1, rotation: 1,
            priority: 1, pos: { x: 0, y: 0 }, replicationSource: 0, clones: [2],
            hdr: false, wcg: false
        },
        {
            name: "DP-2", enabled: true, currentModeId: "2", scale: 1.8, rotation: 8,
            priority: 2, pos: { x: 1920, y: 0 }, replicationSource: 1, clones: [],
            hdr: true, wcg: true
        },
        { name: "HDMI-1", enabled: false, priority: 0 }
    ],
    rotationName: rotation => ({ 1: "none", 2: "left", 4: "inverted", 8: "right" })[rotation] ?? "none",
    supportsHdr: output => output?.name === "DP-2",
    isPrimary: output => output?.priority === 1,
    mirrorSourceName: output => output?.name === "DP-2" ? "DP-1" : "",
    positionFor: output => output?.pos ?? null
};
assert.deepStrictEqual(globalThis.layoutSettings(), [
    "output.DP-1.enable",
    "output.DP-1.mode.1",
    "output.DP-1.scale.1",
    "output.DP-1.rotation.none",
    "output.DP-1.position.0,0",
    "output.DP-1.mirror.none",
    "output.DP-1.primary",
    "output.DP-2.enable",
    "output.DP-2.mode.2",
    "output.DP-2.scale.1.8",
    "output.DP-2.rotation.right",
    "output.DP-2.position.1920,0",
    "output.DP-2.mirror.DP-1",
    "output.DP-2.hdr.enable",
    "output.DP-2.wcg.enable",
    "output.HDMI-1.disable"
]);
'
    check_qml_function "the disabled screen is the only one not described" "$service_js" layoutSettings '
globalThis.root = {
    connected: [
        { name: "DP-1", enabled: false, priority: 1, pos: { x: 0, y: 0 } }
    ],
    rotationName: () => "none",
    supportsHdr: () => true,
    isPrimary: output => output?.priority === 1,
    mirrorSourceName: () => ""
};
assert.deepStrictEqual(globalThis.layoutSettings(), ["output.DP-1.disable"]);
'
    rm -rf "$tmp"
}

test_the_mirror_source_id_becomes_the_source_name() {
    check_qml_function "a replication source id and a clones entry both resolve to a name" "$SERVICE" mirrorSourceName '
globalThis.root = {
    outputs: [
        { id: 1, name: "DP-1", replicationSource: 0, clones: [2] },
        { id: 2, name: "DP-2", replicationSource: 1, clones: [] },
        { id: 3, name: "HDMI-1", replicationSource: 0, clones: [] }
    ]
};
assert.strictEqual(globalThis.mirrorSourceName({ id: 2, replicationSource: 1 }), "DP-1");
assert.strictEqual(globalThis.mirrorSourceName({ id: 2, replicationSource: 0 }), "DP-1");
assert.strictEqual(globalThis.mirrorSourceName({ id: 1, replicationSource: 0 }), "");
assert.strictEqual(globalThis.mirrorSourceName(null), "");
root.outputs = [
    { id: "1", name: "DP-1", replicationSource: "0", clones: [] },
    { id: "2", name: "DP-2", replicationSource: "1", clones: [] }
];
assert.strictEqual(globalThis.mirrorSourceName({ id: "2", replicationSource: "1" }), "DP-1");
assert.strictEqual(globalThis.mirrorSourceName({ id: "2", replicationSource: "99" }), "");
'
}

run_tests
