pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    property string switcherKeybind: KeybindsModel.getKey("windowSwitcher")
    property string switcherReverseKeybind: KeybindsModel.getKey("windowSwitcherReverse")
    readonly property bool isSwitcherOverridden: root.switcherKeybind !== "Alt+Tab"
    readonly property bool isSwitcherReverseOverridden: root.switcherReverseKeybind !== "Alt+Shift+Tab"
    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).tabSwitch : GlobalConfig.tabSwitch

    readonly property list<MenuItem> layoutItems: [
        MenuItem {
            property int value: TabSwitchLayout.Caelestia

            text: qsTr("Carousel")
        },
        MenuItem {
            property int value: TabSwitchLayout.Grid

            text: qsTr("Grid")
        }
    ]

    function openCaptureDialog(name: string, currentKey: string, targetItem: var): void {
        dialogLoader.active = true;
        dialogLoader.item.shortcutName = name;
        dialogLoader.item.currentKey = currentKey;
        dialogLoader.item.targetItem = targetItem;
        dialogLoader.item.open();
    }

    title: qsTr("Window Switcher")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        MonitorTargetSelector {
            id: monitorTarget

            configNode: root.cfg
        }

        Connections {
            function onKeybindsChanged(): void {
                root.switcherKeybind = KeybindsModel.getKey("windowSwitcher");
                root.switcherReverseKeybind = KeybindsModel.getKey("windowSwitcherReverse");
            }

            target: KeybindsModel
        }

        Loader {
            id: dialogLoader

            active: false
            sourceComponent: KeyCaptureDialog {
                onConfirm: (name, newKey) => {
                    KeybindsModel.setKey(name, newKey);
                }
                onClear: (name) => {
                    KeybindsModel.setKey(name, "");
                }
                onUnblocked: {
                    dialogLoader.active = false;
                }
            }
        }

        SettingsSection {
            title: qsTr("General")

            ToggleRow {
                last: !root.cfg.enabled
                text: qsTr("Window switcher")
                subtext: qsTr("Use Caelestia's window switcher for Alt+Tab")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enabled" })
                checked: root.cfg.enabled
                onToggled: {
                    root.cfg.enabled = checked;
                    GlobalConfig.save();
                }
            }

            ShortcutRow {
                visible: root.cfg.enabled
                actionName: "windowSwitcher"
                label: qsTr("Forward")
                keybind: root.switcherKeybind
                isOverridden: root.isSwitcherOverridden
                isShell: true
                onAddClicked: target => root.openCaptureDialog("windowSwitcher", root.switcherKeybind, target)
                onKeybindEdited: newKey => KeybindsModel.setKey("windowSwitcher", newKey)
                onResetClicked: KeybindsModel.resetKey("windowSwitcher")
            }

            ShortcutRow {
                visible: root.cfg.enabled
                actionName: "windowSwitcherReverse"
                label: qsTr("Backward")
                keybind: root.switcherReverseKeybind
                isOverridden: root.isSwitcherReverseOverridden
                isShell: true
                onAddClicked: target => root.openCaptureDialog("windowSwitcherReverse", root.switcherReverseKeybind, target)
                onKeybindEdited: newKey => KeybindsModel.setKey("windowSwitcherReverse", newKey)
                onResetClicked: KeybindsModel.resetKey("windowSwitcherReverse")
            }
        }

        SettingsSection {
            title: qsTr("Behavior")

            ToggleRow {
                text: qsTr("Filter by current desktop")
                subtext: qsTr("Only show windows belonging to the active virtual desktop")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "currentDesktopOnly" })
                checked: root.cfg.currentDesktopOnly
                onToggled: {
                    root.cfg.currentDesktopOnly = checked;
                    GlobalConfig.save();
                    Quickshell.execDetached(["bash", "-c", `
                        kwriteconfig6 --file kwinrc --group "TabBox" --key "DesktopMode" "${checked ? "1" : "0"}"
                        qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
                    `]);
                }
            }

            ToggleRow {
                text: qsTr("Preview window on desktop")
                subtext: qsTr("Highlight and show the window itself on the workspace while cycling Alt+Tab")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "previewOnDesktop" })
                checked: root.cfg.previewOnDesktop
                onToggled: {
                    root.cfg.previewOnDesktop = checked;
                    GlobalConfig.save();
                    Quickshell.execDetached(["bash", "-c", `
                        kwriteconfig6 --file kwinrc --group "TabBox" --key "HighlightWindows" "${checked ? "true" : "false"}"
                        qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
                    `]);
                }
            }
        }

        SettingsSection {
            title: qsTr("Display")

            SelectRow {
                label: qsTr("Layout")
                subtext: qsTr("Carousel scrolls the previews in one row. Grid arranges them like the overview, so each window keeps its shape and position")
                active: root.layoutItems.find(item => item.value === root.cfg.layout) ?? root.layoutItems[0]
                menuItems: root.layoutItems
                onSelected: item => root.cfg.layout = item.value
            }

            ToggleRow {
                text: qsTr("Show minimized windows")
                subtext: qsTr("Include minimized windows in the window switcher")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showMinimized" })
                checked: root.cfg.showMinimized
                onToggled: {
                    root.cfg.showMinimized = checked;
                    GlobalConfig.save();
                    Quickshell.execDetached(["bash", "-c", `
                        kwriteconfig6 --file kwinrc --group "TabBox" --key "MinMode" "${checked ? "0" : "1"}"
                        qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
                    `]);
                }
            }

            ToggleRow {
                text: qsTr("Show windows from all screens")
                subtext: qsTr("Include windows from all connected monitors")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "allScreens" })
                checked: root.cfg.allScreens
                onToggled: {
                    root.cfg.allScreens = checked;
                    GlobalConfig.save();
                    Quickshell.execDetached(["bash", "-c", `
                        kwriteconfig6 --file kwinrc --group "TabBox" --key "MultiScreenMode" "${checked ? "0" : "1"}"
                        qdbus6 org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
                    `]);
                }
            }
        }
    }
}
