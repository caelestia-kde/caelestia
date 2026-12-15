pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import "WindowAnimationSets.js" as AnimSets

PageBase {
    id: root

    readonly property string setupScript: Quickshell.shellPath("scripts/krohnkite_setup.sh")
    property bool updateAvailable: false
    property bool updating: false
    property string latestVersion: ""
    property string animationSet: "smooth"
    property string pendingAnimationSet: ""
    property string animationScript: ""

    property list<MenuItem> animationItems: [
        MenuItem {
            text: qsTr("Smooth")
            value: "smooth"
        },
        MenuItem {
            text: qsTr("Quick")
            value: "snappy"
        },
        MenuItem {
            text: qsTr("Glide")
            value: "glide"
        },
        MenuItem {
            text: qsTr("Dissolve")
            value: "fade"
        },
        MenuItem {
            text: qsTr("Magic Lamp")
            value: "lamp"
        },
        MenuItem {
            text: qsTr("No Animation")
            value: "none"
        }
    ]

    property list<MenuItem> layoutItems: [
        MenuItem { text: qsTr("BTree"); visible: KrohnkiteConfig.binaryTreeLayoutEnabled },
        MenuItem { text: qsTr("Monocle"); visible: KrohnkiteConfig.monocleLayoutEnabled },
        MenuItem { text: qsTr("Floating"); visible: KrohnkiteConfig.floatingLayoutEnabled },
        MenuItem { text: qsTr("Quarter"); visible: KrohnkiteConfig.quarterLayoutEnabled },
        MenuItem { text: qsTr("Spread"); visible: KrohnkiteConfig.spreadLayoutEnabled },
        MenuItem { text: qsTr("Stacked"); visible: KrohnkiteConfig.stackedLayoutEnabled },
        MenuItem { text: qsTr("Stair"); visible: KrohnkiteConfig.stairLayoutEnabled },
        MenuItem { text: qsTr("Columns"); visible: KrohnkiteConfig.columnsLayoutEnabled },
        MenuItem { text: qsTr("Three Column"); visible: KrohnkiteConfig.threeColumnLayoutEnabled },
        MenuItem { text: qsTr("Spiral"); visible: KrohnkiteConfig.spiralLayoutEnabled },
        MenuItem { text: qsTr("Tile"); visible: KrohnkiteConfig.tileLayoutEnabled }
    ]
    property list<string> layoutValues: [
        "BTree", "Monocle", "Floating", "Quarter", "Spread",
        "Stacked", "Stair", "Columns", "ThreeColumn", "Spiral", "Tile"
    ]

    function checkForUpdates(): void {
        if (!checkProc.running)
            checkProc.running = true;
    }

    function triggerUpdate(): void {
        if (!root.updating && !updateProc.running) {
            root.updating = true;
            updateProc.running = true;
        }
    }

    function animationItemFor(id: string): var {
        for (let i = 0; i < root.animationItems.length; i++) {
            if (root.animationItems[i].value === id)
                return root.animationItems[i];
        }
        return null;
    }

    // Reads back what KWin actually has loaded instead of trusting a stored
    // value: another settings page, a manual KWin change or a failed load all
    // have to show up in the dropdown.
    function readAnimationProbe(output: string): void {
        const loaded = {};
        let scaleDuration = 0;
        const lines = String(output ?? "").split("\n");
        for (let i = 0; i < lines.length; i++) {
            const separator = lines[i].indexOf("=");
            if (separator < 0)
                continue;
            const key = lines[i].slice(0, separator).trim();
            const value = lines[i].slice(separator + 1).trim();
            if (value === "")
                continue;
            if (key === "scaleDuration")
                scaleDuration = Number(value) || 0;
            else
                loaded[key] = value === "true";
        }
        root.animationSet = AnimSets.idFor(loaded, scaleDuration);
    }

    function refreshAnimation(): void {
        animationProbe.running = true;
    }

    function applyAnimationSet(id: string): void {
        if (!id)
            return;
        root.pendingAnimationSet = id;
        root.animationSet = id;
        // A second pick while the first script is still talking to KWin would be
        // dropped, so replace the running one: every script starts by unloading
        // what it does not want, which makes the interrupted state harmless.
        if (animationApply.running)
            animationApply.running = false;
        root.animationScript = root.buildAnimationScript(id);
        animationApply.running = true;
    }

    // Builds the KWin side of a preset: the effect switches, the duration each
    // effect reads back, and a verification pass so a silent `loadEffect`
    // failure reaches the user instead of leaving the page on a lie.
    function buildAnimationScript(id: string): string {
        const preset = AnimSets.spec(id);
        const want = AnimSets.effectsFor(id);
        const commands = [];

        if (preset.openClose === "scale") {
            commands.push("kwriteconfig6 --file kwinrc --group Effect-scale --key Duration " + preset.duration);
            commands.push("kwriteconfig6 --file kwinrc --group Effect-scale --key InScale " + preset.scale);
            commands.push("kwriteconfig6 --file kwinrc --group Effect-scale --key OutScale " + preset.scale);
        } else if (preset.openClose === "glide") {
            commands.push("kwriteconfig6 --file kwinrc --group Effect-glide --key Duration " + preset.duration);
        } else if (preset.openClose === "fade") {
            commands.push("kwriteconfig6 --file kwinrc --group Effect-fade --key FadeWindows true");
            commands.push("kwriteconfig6 --file kwinrc --group Effect-fade --key FadeInTime " + preset.duration);
            commands.push("kwriteconfig6 --file kwinrc --group Effect-fade --key FadeOutTime " + preset.duration);
        }
        if (preset.minimize === "magiclamp")
            commands.push("kwriteconfig6 --file kwinrc --group Effect-magiclamp --key AnimationDuration " + AnimSets.minimizeDuration("magiclamp"));

        const unload = [];
        const load = [];
        const checks = [];
        const effects = ["scale", "glide", "fade", "magiclamp", "squash"];
        for (let i = 0; i < effects.length; i++) {
            const effect = effects[i];
            commands.push("kwriteconfig6 --file kwinrc --group Plugins --key " + effect + "Enabled " + (want[effect] ? "true" : "false"));
            if (want[effect]) {
                load.push("qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect " + effect);
                checks.push('[[ "$(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded ' + effect + ' 2>/dev/null)" == "true" ]] || failed="' + effect + '"');
            } else {
                unload.push("qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect " + effect);
            }
        }

        return [].concat(
            commands,
            unload,
            load,
            ["qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true",
                "sleep 0.2",
                'failed=""'],
            checks,
            ['if [[ -n "$failed" ]]; then echo "KWin did not load:$failed" >&2; exit 1; fi']
        ).join("\n");
    }

    title: qsTr("Window Tiling")
    isSubPage: true

    headerActions: [
        IconTextButton {
            visible: root.updateAvailable
            text: root.updating ? qsTr("Updating...") : (root.latestVersion !== "" ? qsTr("Update Krohnkite (v%1)").arg(root.latestVersion) : qsTr("Update Krohnkite"))
            icon: "update"
            type: TextButton.Filled
            enabled: !root.updating
            onClicked: root.triggerUpdate()
        }
    ]

    Component.onCompleted: {
        root.checkForUpdates();
        root.refreshAnimation();
    }

    resources: [
        Process {
            id: checkProc

            command: ["bash", root.setupScript, "--check-update"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const out = text.trim();
                    if (out !== "") {
                        try {
                            const info = JSON.parse(out);
                            root.updateAvailable = Boolean(info.update_available);
                            root.latestVersion = info.latest || "";
                        } catch (e) {
                            root.updateAvailable = false;
                        }
                    }
                }
            }
        },

        Process {
            id: updateProc

            command: ["bash", root.setupScript, "--update"]
            onExited: exitCode => {
                root.updating = false;
                if (exitCode === 0) {
                    root.updateAvailable = false;
                    root.checkForUpdates();
                }
            }
        },

        Process {
            id: installProc

            command: ["bash", root.setupScript, "--install"]
            onExited: exitCode => {
                if (exitCode === 0)
                    root.checkForUpdates();
            }
        },

        Process {
            id: disableProc

            command: ["bash", root.setupScript, "--disable"]
        },

        Process {
            id: animationProbe

            command: ["bash", "-c", `
                for effect in scale glide fade magiclamp squash; do
                    loaded="$(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.isEffectLoaded "$effect" 2>/dev/null || echo false)"
                    printf '%s=%s\n' "$effect" "$loaded"
                done
                printf 'scaleDuration=%s\n' "$(kreadconfig6 --file kwinrc --group Effect-scale --key Duration 2>/dev/null || true)"
            `]
            stdout: StdioCollector {
                onStreamFinished: root.readAnimationProbe(this.text)
            }
        },

        Process {
            id: animationApply

            command: ["bash", "-c", root.animationScript]
            onExited: exitCode => {
                if (exitCode === 0) {
                    GlobalConfig.general.magicLampEnabled = root.pendingAnimationSet === "lamp";
                    GlobalConfig.save();
                } else {
                    Notifs.addShellNotification({
                        appName: "Caelestia",
                        summary: qsTr("Animation set not applied"),
                        body: qsTr("KWin could not load the animations for this set. Check that KWin is running and its effects are installed."),
                        materialIcon: "warning",
                        resident: false
                    });
                }
                root.pendingAnimationSet = "";
                animationRefreshTimer.restart();
            }
        },

        Timer {
            id: animationRefreshTimer

            interval: 500
            repeat: false
            onTriggered: root.refreshAnimation()
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ToggleRow {
            Layout.fillWidth: true
            first: true
            text: qsTr("Window Tiling")
            subtext: qsTr("Automatically tile windows using Krohnkite")
            checked: Config.general.krohnkiteEnabled
            onToggled: {
                GlobalConfig.general.krohnkiteEnabled = checked;
                GlobalConfig.save();
                if (checked) {
                    installProc.running = true;
                } else {
                    disableProc.running = true;
                }
            }
        }

        SelectRow {
            label: qsTr("Switch Layout")
            subtext: qsTr("Triggers the KWin shortcut to switch layout")
            menuItems: root.layoutItems
            active: {
                let idx = root.layoutValues.indexOf(Config.general.krohnkiteLastLayout);
                return idx >= 0 ? root.layoutItems[idx] : null;
            }
            fallbackText: qsTr("Select Layout...")
            fallbackIcon: "dashboard"
            onSelected: item => {
                let layoutName = root.layoutValues[root.layoutItems.indexOf(item)];
                GlobalConfig.general.krohnkiteLastLayout = layoutName;
                GlobalConfig.save();
                Quickshell.execDetached(["qdbus6", "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component.invokeShortcut", "Krohnkite" + layoutName + "Layout"]);
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            last: true
            text: qsTr("Magic lamp minimize")
            subtext: qsTr("Enable the magic lamp effect when minimizing windows")
            reset: ({
                node: GlobalConfig.general,
                setting: "magicLampEnabled"
            })
            checked: Config.general.magicLampEnabled
            onToggled: {
                GlobalConfig.general.magicLampEnabled = checked;
                GlobalConfig.save();
                Quickshell.execDetached(["bash", "-c", `
                    kwriteconfig6 --file kwinrc --group "Plugins" --key "magiclampEnabled" "${checked ? 'true' : 'false'}" 2>/dev/null || true
                    if [[ "${checked ? 'true' : 'false'}" == "true" ]]; then
                        kwriteconfig6 --file kwinrc --group "Plugins" --key "squashEnabled" "false" 2>/dev/null || true
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "squash" 2>/dev/null || true
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect "magiclamp" 2>/dev/null || true
                    else
                        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "magiclamp" 2>/dev/null || true
                    fi
                    qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
                `]);
                animationRefreshTimer.restart();
            }
        }

        SectionHeader {
            Layout.topMargin: Tokens.spacing.medium
            text: qsTr("Window Animations")
        }

        SelectRow {
            first: true
            last: true
            label: qsTr("Animation Set")
            subtext: qsTr("Opening, minimizing and closing in a single preset")
            menuItems: root.animationItems
            active: root.animationItemFor(root.animationSet)
            fallbackText: qsTr("Select Animation...")
            fallbackIcon: "animation"
            onSelected: item => root.applyAnimationSet(item.value)
        }

        WindowAnimationPreview {
            Layout.topMargin: Tokens.spacing.extraSmall
            animationSet: root.animationSet
        }

        KrohnkitePreview {
            Layout.fillWidth: true
            layout: Config.general.krohnkiteLastLayout
            gapBetween: KrohnkiteConfig.screenGapBetween
            gapTop: KrohnkiteConfig.screenGapTop
            gapBottom: KrohnkiteConfig.screenGapBottom
            gapLeft: KrohnkiteConfig.screenGapLeft
            gapRight: KrohnkiteConfig.screenGapRight
        }

        SettingsSection {
            title: qsTr("Gaps")

            IconButton {
                icon: "settings_backup_restore"
                type: IconButton.Text
                onClicked: {
                    KrohnkiteConfig.screenGapBetween = 4
                    KrohnkiteConfig.screenGapTop = 4
                    KrohnkiteConfig.screenGapBottom = 4
                    KrohnkiteConfig.screenGapLeft = 4
                    KrohnkiteConfig.screenGapRight = 4
                }
            }

            StepperRow {
                first: true
                label: qsTr("Gap between windows")
                subtext: qsTr("Space between tiled windows")
                from: 0
                to: 80
                value: KrohnkiteConfig.screenGapBetween
                onMoved: v => KrohnkiteConfig.screenGapBetween = v
            }

            StepperRow {
                label: qsTr("Top Gap")
                subtext: qsTr("Distance from the top screen edge")
                from: 0
                to: 80
                value: KrohnkiteConfig.screenGapTop
                onMoved: v => KrohnkiteConfig.screenGapTop = v
            }

            StepperRow {
                label: qsTr("Bottom Gap")
                subtext: qsTr("Distance from the bottom screen edge")
                from: 0
                to: 80
                value: KrohnkiteConfig.screenGapBottom
                onMoved: v => KrohnkiteConfig.screenGapBottom = v
            }

            StepperRow {
                label: qsTr("Left Gap")
                subtext: qsTr("Distance from the left screen edge")
                from: 0
                to: 80
                value: KrohnkiteConfig.screenGapLeft
                onMoved: v => KrohnkiteConfig.screenGapLeft = v
            }

            StepperRow {
                last: true
                label: qsTr("Right Gap")
                subtext: qsTr("Distance from the right screen edge")
                from: 0
                to: 80
                value: KrohnkiteConfig.screenGapRight
                onMoved: v => KrohnkiteConfig.screenGapRight = v
            }
        }

        SettingsSection {
            title: qsTr("Ignored window classes")

            ConnectedRect {
                Layout.fillWidth: true
                implicitHeight: colLayout.implicitHeight + colLayout.anchors.margins * 2

                ColumnLayout {
                    id: colLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: qsTr("Window Classes")
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: qsTr("Comma-separated window classes to leave untiled")
                            color: Colours.palette.m3onSurfaceVariant
                            font: NexusStyle.secondaryFont
                            wrapMode: Text.Wrap
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        Layout.topMargin: Tokens.spacing.small
                        radius: Tokens.rounding.small
                        color: Colours.layer(Colours.palette.m3surfaceVariant, 2)

                        StyledTextField {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.medium
                            anchors.rightMargin: Tokens.padding.medium
                            verticalAlignment: TextInput.AlignVCenter
                            color: Colours.palette.m3onSurface
                            placeholderText: "krunner,yakuake,spectacle..."
                            text: KrohnkiteConfig.ignoreClass
                            onAccepted: KrohnkiteConfig.ignoreClass = text
                        }
                    }
                }
            }
        }

        SettingsSection {
            title: qsTr("Enabled Layouts")

            ToggleRow {
                text: qsTr("Binary Tree")
                subtext: qsTr("Splits the screen in half recursively")
                checked: KrohnkiteConfig.binaryTreeLayoutEnabled
                onToggled: KrohnkiteConfig.binaryTreeLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Floating")
                subtext: qsTr("Windows are placed freely, without tiling")
                checked: KrohnkiteConfig.floatingLayoutEnabled
                onToggled: KrohnkiteConfig.floatingLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Monocle")
                subtext: qsTr("Displays one window maximized at a time")
                checked: KrohnkiteConfig.monocleLayoutEnabled
                onToggled: KrohnkiteConfig.monocleLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Quarter")
                subtext: qsTr("Tiles windows into four equal quarters")
                checked: KrohnkiteConfig.quarterLayoutEnabled
                onToggled: KrohnkiteConfig.quarterLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Spiral")
                subtext: qsTr("Tiles windows in an inward-spiraling pattern")
                checked: KrohnkiteConfig.spiralLayoutEnabled
                onToggled: KrohnkiteConfig.spiralLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Spread")
                subtext: qsTr("Evenly spreads all windows across the screen")
                checked: KrohnkiteConfig.spreadLayoutEnabled
                onToggled: KrohnkiteConfig.spreadLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Stacked")
                subtext: qsTr("One main window with the rest stacked below or beside")
                checked: KrohnkiteConfig.stackedLayoutEnabled
                onToggled: KrohnkiteConfig.stackedLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Stair")
                subtext: qsTr("Tiles windows descending like a staircase")
                checked: KrohnkiteConfig.stairLayoutEnabled
                onToggled: KrohnkiteConfig.stairLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Three Column")
                subtext: qsTr("Splits the screen into three vertical columns")
                checked: KrohnkiteConfig.threeColumnLayoutEnabled
                onToggled: KrohnkiteConfig.threeColumnLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Tile")
                subtext: qsTr("Standard master and stack tiling layout")
                checked: KrohnkiteConfig.tileLayoutEnabled
                onToggled: KrohnkiteConfig.tileLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Cascade")
                subtext: qsTr("Windows overlap sequentially like a waterfall")
                checked: KrohnkiteConfig.cascadeLayoutEnabled
                onToggled: KrohnkiteConfig.cascadeLayoutEnabled = checked
            }

            ToggleRow {
                text: qsTr("Columns")
                subtext: qsTr("Splits the screen into equal vertical columns")
                checked: KrohnkiteConfig.columnsLayoutEnabled
                onToggled: KrohnkiteConfig.columnsLayoutEnabled = checked
            }
        }
    }
}
