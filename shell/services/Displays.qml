pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var outputs: []
    /// False when KScreen could not be asked at all: an empty list would otherwise read as
    /// "no screens" rather than "kscreen is not installed".
    property bool available: true
    /// True once a successful read has answered with at least one connected output. The
    /// first such read is the baseline, so the displays present at startup are not a hotplug.
    property bool initialized: false
    /// The connected output names from the last successful read, used to spot a new screen.
    property var previousConnected: []
    property var panels: ({})
    readonly property string outputConfigPath: `${Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") || "") + "/.config"}/kwinoutputconfig.json`

    readonly property var connected: root.outputs.filter(output => output.connected)
    readonly property var enabled: root.connected.filter(output => output.enabled)
    readonly property var ordered: root.enabled.slice().sort((a, b) => (a.priority || 0) - (b.priority || 0))
    readonly property var primary: {
        const best = root.ordered.find(output => output.priority === 1);
        return best ?? null;
    }

    readonly property var rotations: ({ 1: "none", 2: "left", 4: "inverted", 8: "right" })
    readonly property var vrrPolicies: ({ 0: "never", 1: "always", 2: "automatic" })
    readonly property var rgbRanges: ({ 0: "automatic", 1: "full", 2: "limited" })

    readonly property int revertSeconds: 10
    property int revertSecondsLeft: 0
    readonly property bool awaitingKeep: root.revertSecondsLeft > 0
    /// The settings that put the layout back; empty when nothing is provisional.
    property list<string> previousLayout: []
    property string identifyTarget: ""

    /// Outputs reappear before KScreen has settled their priorities, and they can come back
    /// in a different order after sleep. The signature covers the order as well as the set,
    /// because a wake can re-announce the same two outputs the other way around.
    readonly property string screenSignature: Quickshell.screens.map(s => s.name).join(",")

    signal layoutApplied
    signal displayConnected()

    /// HDR is offered only for a panel that advertises an HDR transfer function, so the
    /// switch is not there to be flipped on a screen that cannot show the result.
    function supportsHdr(output: var): bool {
        return root.panels[output?.name]?.hdr === true;
    }

    function outputFor(name: string): var {
        return root.outputs.find(output => output.name === name) ?? null;
    }

    function modesFor(output: var): var {
        return (output?.modes ?? []).slice().sort((a, b) => b.size.width * b.size.height - a.size.width * a.size.height || b.refreshRate - a.refreshRate);
    }

    /// Where the screen sits in KScreen's logical layout, and how big it is there. The
    /// pixel size comes from the mode KScreen says is current, turned upright for a
    /// rotated panel and divided by the scale, because that is the coordinate space the
    /// drag preview has to match.
    function outputGeometry(output: var): var {
        const mode = root.modesFor(output).find(candidate => String(candidate.id) === String(output?.currentModeId));
        let width = mode?.size?.width ?? output?.size?.width ?? 1;
        let height = mode?.size?.height ?? output?.size?.height ?? 1;

        if (output?.rotation === 2 || output?.rotation === 8) {
            const swapped = width;
            width = height;
            height = swapped;
        }

        const scale = output?.scale || 1;
        return {
            x: output?.pos?.x ?? 0,
            y: output?.pos?.y ?? 0,
            width: Math.max(1, Math.round(width / scale)),
            height: Math.max(1, Math.round(height / scale))
        };
    }

    function displayMeta(output: var): var {
        return root.panels[output?.name] ?? ({});
    }

    function displayManufacturer(output: var): string {
        return root.displayMeta(output).manufacturer ?? "";
    }

    function displayManufacturerCode(output: var): string {
        return root.displayMeta(output).manufacturerCode ?? "";
    }

    function displayModel(output: var): string {
        return root.displayMeta(output).model ?? "";
    }

    function displayName(output: var): string {
        // KDE calls the panel inside a laptop "Built-in screen" and names a
        // separate monitor by its EDID manufacturer and model. Matching that
        // wording keeps the Nexus page recognisable next to System Settings.
        if (Number(output?.type) === 7 || String(output?.name ?? "").startsWith("eDP") || String(output?.name ?? "").startsWith("LVDS"))
            return qsTr("Built-in screen");

        const manufacturer = root.displayManufacturer(output);
        const model = root.displayModel(output);
        if (manufacturer && model)
            return `${manufacturer} ${model}`;
        return model || manufacturer || output?.name || "";
    }

    /// Keep the primary screen first, then the other enabled screens, then
    /// connectors that are currently switched off. The numbers shown in the
    /// arrangement preview and the identify overlay come from this order.
    function displayOutputs(): var {
        return root.connected.slice().sort((a, b) => {
            if (a.enabled !== b.enabled)
                return a.enabled ? -1 : 1;
            return (a.priority ?? Number.MAX_SAFE_INTEGER) - (b.priority ?? Number.MAX_SAFE_INTEGER);
        });
    }

    function displayIndex(output: var): int {
        if (!output)
            return 0;
        return root.displayOutputs().findIndex(candidate => candidate.name === output.name) + 1;
    }

    /// KScreen calls the primary the enabled output with the lowest priority. A
    /// disabled connector can keep priority 1 after being switched off, so only
    /// the enabled set may take part in the choice.
    function primaryOutput(): var {
        const enabled = root.enabled;
        if (enabled.length === 0)
            return null;

        let primary = enabled[0];
        for (let i = 1; i < enabled.length; i++) {
            if ((enabled[i].priority ?? Number.MAX_SAFE_INTEGER) < (primary.priority ?? Number.MAX_SAFE_INTEGER))
                primary = enabled[i];
        }
        return primary;
    }

    function setPosition(name: string, x: int, y: int): void {
        root.apply([`output.${name}.position.${x},${y}`]);
    }

    function makePrimary(name: string): void {
        root.apply([`output.${name}.primary`]);
    }

    function hasMirroring(): bool {
        return root.enabled.some(output => (output.replicationSource ?? 0) !== 0 || (output.clones ?? []).length > 0);
    }

    function multipleMode(): string {
        if (root.connected.length > 1 && root.enabled.length <= 1)
            return "only";
        if (root.hasMirroring())
            return "duplicate";
        return "extend";
    }

    function setMultipleMode(name: string, mode: string): void {
        if (mode !== "only" && mode !== "extend" && mode !== "duplicate")
            return;

        const settings = [];
        if (mode === "only") {
            settings.push(`output.${name}.enable`, `output.${name}.mirror.none`);
            for (const output of root.connected) {
                if (output.name !== name)
                    settings.push(`output.${output.name}.disable`);
            }
        } else if (mode === "extend") {
            for (const output of root.connected)
                settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.none`);
        } else {
            settings.push(`output.${name}.enable`, `output.${name}.mirror.none`);
            for (const output of root.connected) {
                if (output.name !== name)
                    settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.${name}`);
            }
        }
        root.apply(settings);
    }

    function multipleModeOptions(): var {
        const options = [
            {
                text: qsTr("Extend"),
                value: "extend",
                icon: "splitscreen_landscape",
                description: qsTr("Use all connected displays")
            },
            {
                text: qsTr("Duplicate"),
                value: "duplicate",
                icon: "tv_displays",
                description: qsTr("Show the same picture on every display")
            }
        ];
        for (const output of root.displayOutputs()) {
            options.push({
                text: qsTr("Only display %1").arg(root.displayIndex(output)),
                value: `only:${output.name}`,
                icon: "monitor",
                iconText: String(root.displayIndex(output)),
                description: root.displayName(output)
            });
        }
        return options;
    }

    function multipleModeValue(): string {
        const mode = root.multipleMode();
        if (mode === "only") {
            const only = root.enabled[0] ?? null;
            return only ? `only:${only.name}` : "only";
        }
        return mode;
    }

    function applyMultipleModeValue(value: string): void {
        if (value.startsWith("only:")) {
            root.setMultipleMode(value.substring(5), "only");
            return;
        }
        const source = root.primaryOutput()?.name ?? root.enabled[0]?.name ?? root.connected[0]?.name ?? "";
        root.setMultipleMode(source, value);
    }

    /// Called after a successful read. The first read with connected outputs is only the
    /// baseline; after that a new name appearing alongside another screen means a display
    /// was plugged in, while a mere layout or mode change leaves the list looking the same.
    function trackConnectedOutputs(): void {
        const names = root.connected.map(output => output.name);
        if (!root.initialized) {
            if (names.length === 0)
                return;
            root.initialized = true;
            root.previousConnected = names;
            return;
        }

        const appeared = names.some(name => !root.previousConnected.includes(name));
        root.previousConnected = names;
        if (appeared && names.length > 1)
            root.displayConnected();
    }

    /// The output an output mirrors, found by its replication source id, or failing that
    /// from the clones list of the output it copies. KScreen reports the link from both
    /// sides, and a revert has to spell it as the source's name, not as its id.
    function mirrorSourceName(output: var): string {
        const sourceId = output?.replicationSource ?? 0;
        if (sourceId) {
            const source = root.outputs.find(candidate => String(candidate.id) === String(sourceId));
            if (source)
                return source.name;
        }

        for (const candidate of root.outputs) {
            if ((candidate?.clones ?? []).some(id => String(id) === String(output?.id)))
                return candidate.name;
        }
        return "";
    }

    function modeLabel(mode: var): string {
        return `${mode.size.width} x ${mode.size.height} · ${Math.round(mode.refreshRate)} Hz`;
    }

    function rotationName(rotation: int): string {
        return root.rotations[rotation] ?? "none";
    }

    function supportsVrr(output: var): bool {
        return output?.vrrPolicy !== undefined && output?.vrrPolicy !== null;
    }

    function vrrName(output: var): string {
        return root.vrrPolicies[output?.vrrPolicy] ?? "never";
    }

    function supportsRgbRange(output: var): bool {
        return output?.rgbRange !== undefined && output?.rgbRange !== null;
    }

    function rgbRangeName(output: var): string {
        return root.rgbRanges[output?.rgbRange] ?? "automatic";
    }

    function iccProfileFor(output: var): string {
        return output?.iccProfilePath ?? "";
    }

    function isPrimary(output: var): bool {
        const primary = root.primaryOutput();
        return primary !== null && output?.name === primary.name;
    }

    function positionFor(output: var): point {
        const pos = output?.pos;
        if (!pos || pos.x === undefined || pos.y === undefined)
            return null;
        return Qt.point(pos.x, pos.y);
    }

    function mirrorOf(output: var): string {
        const sourceId = output?.replicationSource ?? 0;
        if (sourceId <= 0)
            return "none";
        const source = root.enabled.find(o => o.id === sourceId);
        return source?.name ?? "none";
    }

    function refresh(): void {
        readProcess.running = false;
        readProcess.running = true;

        panelsProcess.running = false;
        panelsProcess.running = true;
    }

    function apply(settings: list<string>): void {
        if (settings.length === 0)
            return;

        // The layout the change is about to replace is what an unanswered prompt puts back,
        // so it comes from the layout KScreen last confirmed, and stays put while a prompt is
        // still open on an earlier change.
        if (root.previousLayout.length === 0)
            root.previousLayout = root.layoutSettings();

        root.revertSecondsLeft = root.revertSeconds;
        revertTimer.restart();

        writeProcess.command = ["kscreen-doctor", ...settings];
        writeProcess.running = true;
    }

    function layoutSettings(): list<string> {
        const settings = [];
        for (const output of root.connected) {
            settings.push(`output.${output.name}.${output.enabled ? "enable" : "disable"}`);
            if (!output.enabled)
                continue;
            settings.push(`output.${output.name}.mode.${output.currentModeId}`);
            settings.push(`output.${output.name}.scale.${output.scale}`);
            settings.push(`output.${output.name}.rotation.${root.rotationName(output.rotation)}`);
            const pos = root.positionFor(output);
            if (pos)
                settings.push(`output.${output.name}.position.${pos.x},${pos.y}`);
            const mirrorSource = root.mirrorSourceName(output);
            settings.push(`output.${output.name}.mirror.${mirrorSource || "none"}`);
            if (root.isPrimary(output))
                settings.push(`output.${output.name}.primary`);
            if (root.supportsHdr(output))
                settings.push(`output.${output.name}.hdr.${output.hdr ? "enable" : "disable"}`, `output.${output.name}.wcg.${output.wcg ? "enable" : "disable"}`);
        }
        return settings;
    }

    function keepLayout(): void {
        revertTimer.stop();
        root.revertSecondsLeft = 0;
        root.previousLayout = [];
    }

    function revertLayout(): void {
        revertTimer.stop();
        root.revertSecondsLeft = 0;

        // QML's list property is shared by reference: copy it before clearing the
        // property, otherwise the snapshot empties and the revert becomes a no-op.
        const previous = root.previousLayout.slice();
        root.previousLayout = [];
        if (previous.length === 0)
            return;

        writeProcess.command = ["kscreen-doctor", ...previous];
        writeProcess.running = true;
    }

    function setEnabled(name: string, on: bool): void {
        root.apply([`output.${name}.${on ? "enable" : "disable"}`]);
    }

    function setMode(name: string, modeId: string): void {
        root.apply([`output.${name}.mode.${modeId}`]);
    }

    function setScale(name: string, scale: real): void {
        root.apply([`output.${name}.scale.${scale}`]);
    }

    function setRotation(name: string, rotation: int): void {
        root.apply([`output.${name}.rotation.${root.rotationName(rotation)}`]);
    }

    function setHdr(name: string, on: bool): void {
        root.apply([`output.${name}.hdr.${on ? "enable" : "disable"}`, `output.${name}.wcg.${on ? "enable" : "disable"}`]);
    }

    function setPrimary(name: string): void {
        root.apply([`output.${name}.primary`]);
    }

    function setMirror(name: string, target: string): void {
        root.apply([`output.${name}.mirror.${target || "none"}`]);
    }

    function setVrr(name: string, policy: int): void {
        root.apply([`output.${name}.vrrpolicy.${root.vrrPolicies[policy] ?? "never"}`]);
    }

    function setRgbRange(name: string, range: int): void {
        root.apply([`output.${name}.rgbrange.${root.rgbRanges[range] ?? "automatic"}`]);
    }

    function setIccProfile(name: string, path: string): void {
        root.apply([`output.${name}.iccprofile.${path || ""}`]);
    }

    function projectionMode(): string {
        const enabledCount = root.enabled.length;
        if (enabledCount <= 1)
            return "single";
        for (const output of root.enabled) {
            if (root.mirrorOf(output) !== "none")
                return "duplicate";
        }
        return "extend";
    }

    function identifyOutput(name: string): void {
        root.identifyTarget = name;
        identifyTimer.restart();
    }

    function setProjection(mode: string): void {
        const primaryName = root.primary?.name ?? root.ordered[0]?.name ?? "";
        if (!primaryName)
            return;

        const settings = [];
        for (const output of root.connected) {
            if (mode === "extend") {
                settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.none`);
            } else if (mode === "duplicate") {
                if (output.name === primaryName)
                    settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.none`);
                else
                    settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.${primaryName}`);
            } else if (output.name === primaryName) {
                settings.push(`output.${output.name}.enable`, `output.${output.name}.mirror.none`);
            } else {
                settings.push(`output.${output.name}.disable`);
            }
        }
        root.apply(settings);
    }

    Component.onCompleted: root.refresh()

    onScreenSignatureChanged: settleTimer.restart()

    IpcHandler {
        function identify(name: string): void { root.identifyOutput(name); }
        function projection(): string { return root.projectionMode(); }
        function setProjection(mode: string): void { root.setProjection(mode); }
        function list(): string { return root.connected.map(o => o.name).join(", "); }

        target: "displays"
    }

    Timer {
        id: identifyTimer

        interval: 2000
        repeat: false

        onTriggered: root.identifyTarget = ""
    }

    Timer {
        id: settleTimer

        interval: 1000

        onTriggered: root.refresh()
    }

    // Plasma's own display configuration writes this file through KWin. Watching
    // it keeps the Nexus preview pointed at the layout the rest of the desktop
    // is actually using, including changes made in System Settings.
    FileView {
        id: outputConfig

        path: root.outputConfigPath
        watchChanges: true
        printErrors: false

        onFileChanged: {
            reload();
            outputConfigTimer.restart();
        }
    }

    Timer {
        id: outputConfigTimer

        interval: 250
        onTriggered: root.refresh()
    }

    Process {
        id: readProcess

        command: ["kscreen-doctor", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.outputs = JSON.parse(text).outputs ?? [];
                    root.available = true;
                    root.trackConnectedOutputs();
                } catch (error) {
                    root.outputs = [];
                    root.available = false;
                }
            }
        }

        onExited: code => {
            if (code !== 0) {
                root.outputs = [];
                root.available = false;
            }
        }
    }

    Process {
        id: panelsProcess

        command: ["python3", Quickshell.shellPath("scripts/panel_capabilities.py")]

        stdout: StdioCollector {
            onStreamFinished: {
                let reports = [];
                try {
                    reports = JSON.parse(text);
                } catch (error) {
                    // An unreadable EDID is not an error worth a page of its own: the HDR
                    // row simply stays away, because nothing claimed the screen can do it.
                    reports = [];
                }

                const panels = {};
                for (const report of reports)
                    panels[report.output] = report;
                root.panels = panels;
            }
        }
    }

    Process {
        id: writeProcess

        onExited: {
            root.refresh();
            root.layoutApplied();
        }
    }

    Timer {
        id: revertTimer

        interval: 1000
        repeat: true

        onTriggered: {
            root.revertSecondsLeft -= 1;
            if (root.revertSecondsLeft <= 0)
                root.revertLayout();
        }
    }
}
