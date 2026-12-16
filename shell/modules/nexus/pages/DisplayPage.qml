pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> scaleItems: [
        MenuItem {
            text: "100%"
            value: "1"
        },
        MenuItem {
            text: "125%"
            value: "1.25"
        },
        MenuItem {
            text: "150%"
            value: "1.5"
        },
        MenuItem {
            text: "160%"
            value: "1.6"
        },
        MenuItem {
            text: "170%"
            value: "1.7"
        },
        MenuItem {
            text: "175%"
            value: "1.75"
        },
        MenuItem {
            text: "200%"
            value: "2"
        },
        MenuItem {
            text: "250%"
            value: "2.5"
        },
        MenuItem {
            text: "300%"
            value: "3"
        }
    ]

    readonly property list<MenuItem> rotationItems: [
        MenuItem {
            text: qsTr("Normal")
            value: 1
        },
        MenuItem {
            text: qsTr("Left")
            value: 2
        },
        MenuItem {
            text: qsTr("Upside down")
            value: 4
        },
        MenuItem {
            text: qsTr("Right")
            value: 8
        }
    ]

    readonly property list<MenuItem> vrrItems: [
        MenuItem {
            text: qsTr("Never")
            value: 0
        },
        MenuItem {
            text: qsTr("Always")
            value: 1
        },
        MenuItem {
            text: qsTr("Automatic")
            value: 2
        }
    ]

    readonly property list<MenuItem> rgbRangeItems: [
        MenuItem {
            text: qsTr("Automatic")
            value: 0
        },
        MenuItem {
            text: qsTr("Full")
            value: 1
        },
        MenuItem {
            text: qsTr("Limited")
            value: 2
        }
    ]

    /// The selected display always resolves to something usable so the rows can bind to
    /// an output while KScreen is still answering for the first time.
    readonly property var emptyOutput: ({
            name: "",
            enabled: false,
            scale: 1,
            rotation: 1,
            modes: [],
            size: {
                width: 0,
                height: 0
            },
            sizeMM: {
                width: 0,
                height: 0
            },
            pos: {
                x: 0,
                y: 0
            }
        })
    readonly property var selected: root.outputFor(root.selectedOutput)
    readonly property bool hasDisplays: Displays.connected.length > 0

    property string selectedOutput: ""
    property bool identifyVisible: false
    readonly property var mirrorOptions: {
        const options = [{ label: qsTr("None"), value: "none" }];
        for (const output of Displays.enabled) {
            if (output.name !== root.selected.name)
                options.push({ label: output.name, value: output.name });
        }
        return options;
    }

    function outputFor(name: string): var {
        const outputs = Displays.connected;
        return outputs.find(output => output.name === name)
            ?? Displays.primaryOutput()
            ?? Displays.enabled[0]
            ?? outputs[0]
            ?? root.emptyOutput;
    }

    function ensureSelection(): void {
        if (root.selectedOutput.length > 0 && Displays.connected.some(output => output.name === root.selectedOutput))
            return;
        const fallback = Displays.primaryOutput() ?? Displays.enabled[0] ?? Displays.connected[0] ?? null;
        root.selectedOutput = fallback ? String(fallback.name) : "";
    }

    function displayLabel(output: var): string {
        const name = Displays.displayName(output);
        return name.length > 0 ? name : (output?.name ?? "");
    }

    function displayMenuLabel(output: var): string {
        const base = root.displayLabel(output);
        const label = output && !output.enabled ? qsTr("%1 (off)").arg(base) : base;
        const index = Displays.displayIndex(output);
        return index > 0 ? `${index}. ${label}` : label;
    }

    function displayCaption(output: var): string {
        const parts = [Displays.displayManufacturer(output), Displays.displayModel(output)].filter(part => part.length > 0);
        return parts.join(" · ");
    }

    function identify(): void {
        root.identifyVisible = true;
        identifyTimer.restart();
    }

    function targetDpi(diagonalInches: real): real {
        const distance = Math.max(30, 40 + 2.2 * (diagonalInches - 13.5));
        return 96 * 63 / distance;
    }

    /// A scale or rotation the menu does not list leaves `active` empty on purpose: the
    /// button then shows what the screen really is instead of the nearest preset.
    function scaleItem(output: var): MenuItem {
        const value = String(output?.scale ?? "");
        return root.scaleItems.find(item => item.value === value) ?? null;
    }

    function rotationItem(output: var): MenuItem {
        return root.rotationItems.find(item => item.value === output?.rotation) ?? null;
    }

    function currentMode(output: var): var {
        return Displays.modesFor(output).find(mode => String(mode.id) === String(output?.currentModeId)) ?? null;
    }

    function resolutionKey(mode: var): string {
        return mode ? `${mode.size.width}x${mode.size.height}` : "";
    }

    function currentResolution(output: var): string {
        return root.resolutionKey(root.currentMode(output));
    }

    function currentRefreshRate(output: var): int {
        const mode = root.currentMode(output);
        return mode ? Math.round(mode.refreshRate) : 0;
    }

    /// One entry per pixel size, largest first, which is the order the modes already
    /// arrive in.
    function resolutionOptions(output: var): var {
        const options = [];
        const seen = ({});
        for (const mode of Displays.modesFor(output)) {
            const key = root.resolutionKey(mode);
            if (seen[key])
                continue;
            seen[key] = true;
            options.push({
                value: key,
                label: `${mode.size.width} x ${mode.size.height}`
            });
        }
        return options;
    }

    /// Only the rates the current pixel size can run, fastest first. A refresh rate
    /// that is not offered by the chosen resolution has no meaning, so the two groups
    /// narrow each other instead of showing every mode of the screen twice.
    function refreshRateOptions(output: var): var {
        const mode = root.currentMode(output);
        if (!mode)
            return [];

        const options = [];
        const seen = ({});
        for (const candidate of Displays.modesFor(output)) {
            if (candidate.size.width !== mode.size.width || candidate.size.height !== mode.size.height)
                continue;
            const rate = Math.round(candidate.refreshRate);
            if (seen[rate])
                continue;
            seen[rate] = true;
            options.push({
                value: rate,
                label: `${rate} Hz`
            });
        }
        return options;
    }

    /// Keep the refresh rate across a resolution change when the new size offers it,
    /// and fall back to the fastest one when it does not.
    function selectResolution(output: var, resolution: string): void {
        const modes = Displays.modesFor(output).filter(mode => root.resolutionKey(mode) === resolution);
        if (modes.length === 0)
            return;

        const wanted = root.currentRefreshRate(output);
        const target = modes.find(mode => Math.round(mode.refreshRate) === wanted) ?? modes[0];
        Displays.setMode(output.name, String(target.id));
    }

    function selectRefreshRate(output: var, rate: int): void {
        const current = root.currentMode(output);
        if (!current)
            return;

        const target = Displays.modesFor(output).find(mode =>
            mode.size.width === current.size.width
            && mode.size.height === current.size.height
            && Math.round(mode.refreshRate) === rate);
        if (target)
            Displays.setMode(output.name, String(target.id));
    }

    /// The preset the panel's own density asks for, so the interface keeps the size it has on
    /// a screen that dense instead of shrinking on a finer one. A panel that does not report
    /// its size has no recommendation to offer.
    function recommendedScaleItem(output: var): MenuItem {
        const mode = root.currentMode(output);
        const sizeMm = output?.sizeMM;
        const pixels = mode ? Math.hypot(mode.size.width, mode.size.height) : 0;
        const millimetres = sizeMm ? Math.hypot(sizeMm.width, sizeMm.height) : 0;
        if (pixels === 0 || millimetres === 0)
            return null;

        const inches = millimetres / 25.4;
        const ideal = pixels / inches / root.targetDpi(inches);
        let best = root.scaleItems[0];
        for (let i = 1; i < root.scaleItems.length; i++) {
            const candidate = root.scaleItems[i];
            if (Math.abs(Number(candidate.value) - ideal) < Math.abs(Number(best.value) - ideal))
                best = candidate;
        }
        return best;
    }

    title: qsTr("Displays")

    Component.onCompleted: {
        root.ensureSelection();
        Displays.refresh();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        StyledText {
            Layout.fillWidth: true
            visible: !Displays.available
            text: qsTr("Screen settings need Plasma's kscreen package. Install it to manage displays here.")
            color: Colours.palette.m3onSurfaceVariant
            font: NexusStyle.secondaryFont
            wrapMode: Text.Wrap
        }

        Timer {
            id: identifyTimer

            interval: 3000
            onTriggered: root.identifyVisible = false
        }

        Connections {
            function onOutputsChanged(): void {
                root.ensureSelection();
            }

            target: Displays
        }

        SettingsSection {
            visible: root.hasDisplays
            Layout.fillWidth: true
            firstGroup: true
            title: qsTr("Display arrangement")
            description: qsTr("Drag the displays to match how they sit on your desk")

            DisplayArrangement {
                selectedOutput: root.selectedOutput
                onDisplaySelected: name => root.selectedOutput = name
                onDisplayMoved: (name, x, y) => Displays.setPosition(name, x, y)
                onIdentifyRequested: root.identify()
                onDetectRequested: Displays.refresh()
                footerActive: Displays.connected.length > 1

                footer: Component {
                    SelectRow {
                        id: multipleModeRow

                        readonly property string modeValue: Displays.multipleModeValue()
                        readonly property MenuItem modeItem: multipleModeVariants.instances.find(item => item.value === multipleModeRow.modeValue) ?? null

                        color: "transparent"
                        border.width: 0
                        topLeftRadius: 0
                        topRightRadius: 0
                        bottomLeftRadius: 0
                        bottomRightRadius: 0
                        label: qsTr("Multiple displays")
                        subtext: qsTr("How the connected screens share the desktop")
                        menuItems: multipleModeVariants.instances
                        active: multipleModeRow.modeItem
                        fallbackText: multipleModeRow.modeItem?.text ?? ""
                        onSelected: item => {
                            const value = String(item.value);
                            if (value.startsWith("only:")) {
                                const target = value.substring(5);
                                root.selectedOutput = target;
                                Displays.setMultipleMode(target, "only");
                            } else {
                                Displays.setMultipleMode(root.selected.name, value);
                            }
                        }

                        Variants {
                            id: multipleModeVariants

                            model: Displays.multipleModeOptions()

                            MenuItem {
                                required property var modelData

                                text: modelData.text
                                description: modelData.description ?? ""
                                value: modelData.value
                            }
                        }
                    }
                }
            }
        }

        SettingsSection {
            visible: root.hasDisplays && Displays.enabled.length > 1
            Layout.fillWidth: true
            title: qsTr("Layout")

            ToggleRow {
                text: qsTr("Remember window locations")
                subtext: qsTr("Put windows back where they were when the same screens reconnect")
                checked: GlobalConfig.general.rememberWindowLocations
                onToggled: GlobalConfig.general.rememberWindowLocations = checked
            }

            ToggleRow {
                text: qsTr("Minimize windows on disconnect")
                subtext: qsTr("Hide windows that were on a screen when that screen goes away")
                checked: GlobalConfig.general.minimizeOnMonitorDisconnect
                onToggled: GlobalConfig.general.minimizeOnMonitorDisconnect = checked
            }
        }

        SettingsSection {
            visible: root.hasDisplays
            Layout.fillWidth: true
            title: qsTr("Display settings")

            SelectRow {
                label: qsTr("Display")
                subtext: root.displayCaption(root.selected).length > 0 ? root.displayCaption(root.selected) : qsTr("Which screen these settings apply to")
                menuItems: displayVariants.instances
                active: displayVariants.instances.find(item => String(item.value) === root.selected.name) ?? null
                fallbackText: root.displayMenuLabel(root.selected)
                onSelected: item => root.selectedOutput = String(item.value)

                Variants {
                    id: displayVariants

                    model: Displays.displayOutputs()

                    MenuItem {
                        required property var modelData

                        text: root.displayMenuLabel(modelData)
                        value: modelData.name
                    }
                }
            }

            ToggleRow {
                visible: root.selected.name.length > 0
                text: qsTr("Enabled")
                subtext: Displays.enabled.length > 1 || !root.selected.enabled ? qsTr("Drives a picture for this screen") : qsTr("The last enabled screen has to stay on")
                checked: root.selected.enabled
                enabled: Displays.enabled.length > 1 || !root.selected.enabled
                onToggled: Displays.setEnabled(root.selected.name, checked)
            }

            SelectRow {
                visible: root.resolutionOptions(root.selected).length > 0
                label: qsTr("Resolution")
                subtext: qsTr("How many pixels the screen draws")
                menuItems: resolutionVariants.instances
                active: resolutionVariants.instances.find(item => String(item.value) === root.currentResolution(root.selected)) ?? null
                fallbackText: root.currentResolution(root.selected)
                onSelected: item => root.selectResolution(root.selected, String(item.value))

                Variants {
                    id: resolutionVariants

                    model: root.resolutionOptions(root.selected)

                    MenuItem {
                        required property var modelData

                        text: modelData.label
                        value: modelData.value
                    }
                }
            }

            SelectRow {
                visible: root.refreshRateOptions(root.selected).length > 0
                label: qsTr("Refresh rate")
                subtext: qsTr("How many times a second the picture updates")
                menuItems: refreshRateVariants.instances
                active: refreshRateVariants.instances.find(item => String(item.value) === String(root.currentRefreshRate(root.selected))) ?? null
                fallbackText: `${root.currentRefreshRate(root.selected)} Hz`
                onSelected: item => root.selectRefreshRate(root.selected, Number(item.value))

                Variants {
                    id: refreshRateVariants

                    model: root.refreshRateOptions(root.selected)

                    MenuItem {
                        required property var modelData

                        text: modelData.label
                        value: modelData.value
                    }
                }
            }

            SelectRow {
                label: qsTr("Scale")
                subtext: qsTr("How large everything is drawn")
                menuItems: root.scaleItems
                active: root.scaleItem(root.selected)
                recommended: root.recommendedScaleItem(root.selected)
                fallbackText: `${Math.round(root.selected.scale * 100)}%`
                onSelected: item => Displays.setScale(root.selected.name, Number(item.value))
            }

            SelectRow {
                label: qsTr("Rotation")
                subtext: qsTr("Turn the picture to match how the screen stands")
                menuItems: root.rotationItems
                active: root.rotationItem(root.selected)
                fallbackText: Displays.rotationName(root.selected.rotation)
                onSelected: item => Displays.setRotation(root.selected.name, item.value)
            }

            ToggleRow {
                visible: Displays.supportsHdr(root.selected)
                text: qsTr("HDR")
                subtext: qsTr("High dynamic range, and the wide color gamut that goes with it")
                checked: root.selected.hdr
                onToggled: Displays.setHdr(root.selected.name, checked)
            }

            SelectRow {
                visible: root.selected.name.length > 0 && root.selected.enabled && Displays.enabled.length > 1
                label: qsTr("Mirror")
                subtext: qsTr("Show the same picture as another screen")
                menuItems: mirrorVariants.instances
                active: mirrorVariants.instances.find(item => item.value === Displays.mirrorOf(root.selected)) ?? null
                fallbackText: qsTr("None")
                onSelected: item => Displays.setMirror(root.selected.name, String(item.value))

                Variants {
                    id: mirrorVariants

                    model: root.mirrorOptions

                    MenuItem {
                        required property var modelData

                        text: modelData.label
                        value: modelData.value
                    }
                }
            }

            SelectRow {
                visible: Displays.supportsVrr(root.selected)
                label: qsTr("Variable refresh rate")
                subtext: qsTr("Follow the game's frame rate instead of a fixed refresh")
                menuItems: root.vrrItems
                active: root.vrrItems.find(item => item.value === root.selected.vrrPolicy) ?? null
                fallbackText: Displays.vrrName(root.selected)
                onSelected: item => Displays.setVrr(root.selected.name, item.value)
            }

            SelectRow {
                visible: Displays.supportsRgbRange(root.selected)
                label: qsTr("RGB range")
                subtext: qsTr("Automatic, full or limited color levels")
                menuItems: root.rgbRangeItems
                active: root.rgbRangeItems.find(item => item.value === root.selected.rgbRange) ?? null
                fallbackText: Displays.rgbRangeName(root.selected)
                onSelected: item => Displays.setRgbRange(root.selected.name, item.value)
            }

            TextFieldRow {
                visible: root.selected.name.length > 0
                label: qsTr("Color profile")
                subtext: qsTr("Path to an ICC profile, or empty to use the display default")
                placeholderText: qsTr("None")
                value: Displays.iccProfileFor(root.selected)
                onEditingFinished: text => Displays.setIccProfile(root.selected.name, text)
            }

            RowButton {
                visible: root.selected.name.length > 0
                icon: "center_focus_strong"
                text: qsTr("Identify")
                onClicked: Displays.identifyOutput(root.selected.name)
            }

            RowButton {
                visible: root.selected.name.length > 0 && root.selected.enabled && Displays.enabled.length > 1 && !Displays.isPrimary(root.selected)
                icon: "star"
                text: qsTr("Make this my main display")
                onClicked: Displays.makePrimary(root.selected.name)
            }
        }

        SettingsSection {
            title: qsTr("Input")

            NavRow {
                icon: "mouse"
                label: qsTr("Mouse & touchpad")
                status: qsTr("Speed, tap to click, natural scrolling")
                onClicked: Launch.kcm("kcm_touchpad")
            }

            NavRow {
                icon: "keyboard"
                label: qsTr("Keyboard")
                status: qsTr("Repeat rate, layouts, advanced settings")
                onClicked: Launch.kcm("kcm_keyboard")
            }
        }

        Loader {
            active: root.identifyVisible
            Layout.preferredHeight: 0
            sourceComponent: Component {
                DisplayIdentify {}
            }
        }
    }
}
