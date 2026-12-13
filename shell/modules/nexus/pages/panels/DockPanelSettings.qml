pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> positionItems: [
        MenuItem {
            property string value: "bottom"

            text: qsTr("Bottom")
        },
        MenuItem {
            property string value: "top"

            text: qsTr("Top")
        },
        MenuItem {
            property string value: "left"

            text: qsTr("Left")
        },
        MenuItem {
            property string value: "right"

            text: qsTr("Right")
        }
    ]

    readonly property list<MenuItem> alignmentItems: [
        MenuItem {
            property string value: "center"

            text: qsTr("Center")
        },
        MenuItem {
            property string value: "start"

            text: qsTr("Start")
        },
        MenuItem {
            property string value: "end"

            text: qsTr("End")
        }
    ]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).dockPanel : GlobalConfig.dockPanel

    title: qsTr("Dock panel settings")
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

        SettingsSection {
            firstGroup: true
            title: qsTr("Position & Alignment")

            SelectRow {
                label: qsTr("Screen edge")
                subtext: qsTr("Position of the floating dock on the screen")
                menuItems: root.positionItems
                active: {
                    for (let i = 0; i < root.positionItems.length; i++) {
                        if (root.positionItems[i].value === root.cfg.position)
                            return root.positionItems[i];
                    }
                    return root.positionItems[0];
                }
                fallbackIcon: "dock_to_bottom"
                onSelected: item => root.cfg.position = item.value
            }

            SelectRow {
                label: qsTr("Alignment")
                subtext: qsTr("Placement along the chosen screen edge")
                menuItems: root.alignmentItems
                active: {
                    for (let i = 0; i < root.alignmentItems.length; i++) {
                        if (root.alignmentItems[i].value === root.cfg.alignment)
                            return root.alignmentItems[i];
                    }
                    return root.alignmentItems[0];
                }
                fallbackIcon: "align_horizontal_center"
                onSelected: item => root.cfg.alignment = item.value
            }
        }

        SettingsSection {
            title: qsTr("Behavior & Visibility")

            ToggleRow {
                text: qsTr("Always visible")
                subtext: qsTr("Keep the dock visible on screen at all times instead of auto-hiding")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "persistent" })
                checked: root.cfg.persistent
                onToggled: root.cfg.persistent = checked
            }

            ToggleRow {
                text: qsTr("Intelligent auto-hide")
                subtext: qsTr("Only hide the dock when an open window overlaps its area")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dodgeWindows" })
                checked: root.cfg.dodgeWindows
                enabled: !root.cfg.persistent
                opacity: enabled ? 1.0 : 0.5
                onToggled: root.cfg.dodgeWindows = checked
            }

            ToggleRow {
                text: qsTr("Dodge focused window only")
                subtext: qsTr("Only hide when the focused window overlaps the dock")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dodgeFocusedOnly" })
                checked: root.cfg.dodgeFocusedOnly
                enabled: !root.cfg.persistent && root.cfg.dodgeWindows
                opacity: enabled ? 1.0 : 0.5
                onToggled: root.cfg.dodgeFocusedOnly = checked
            }

            ToggleRow {
                text: qsTr("Reveal on mouse hover")
                subtext: qsTr("Show the auto-hidden dock when hovering over the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showOnHover" })
                checked: root.cfg.showOnHover
                enabled: !root.cfg.persistent
                opacity: enabled ? 1.0 : 0.5
                onToggled: root.cfg.showOnHover = checked
            }

            StepperRow {
                label: qsTr("Hover reveal delay")
                subtext: qsTr("Milliseconds to wait before revealing the hidden dock on mouse hover")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "autoHideDelay" })
                value: root.cfg.autoHideDelay
                from: 0
                to: 1000
                stepSize: 50
                enabled: !root.cfg.persistent && root.cfg.showOnHover
                opacity: enabled ? 1.0 : 0.5
                onMoved: v => root.cfg.autoHideDelay = v
            }

            StepperRow {
                label: qsTr("Drag threshold")
                subtext: qsTr("Pixels dragged across the edge before the dock reveals or hides")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dragThreshold" })
                value: root.cfg.dragThreshold
                from: 0
                to: 100
                stepSize: 5
                onMoved: v => root.cfg.dragThreshold = v
            }

            ToggleRow {
                text: qsTr("Reserve screen space")
                subtext: qsTr("Keep maximized windows out of the dock's area")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "reserveSpace" })
                checked: root.cfg.reserveSpace
                onToggled: root.cfg.reserveSpace = checked
            }
        }

        SettingsSection {
            title: qsTr("Dimensions & Sizing")

            ToggleRow {
                text: qsTr("Island mode")
                subtext: qsTr("Detach the dock from screen edges into a floating island pill")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "islands" })
                checked: root.cfg.islands
                onToggled: root.cfg.islands = checked
            }

            ToggleRow {
                text: qsTr("Fixed length")
                subtext: qsTr("Set a fixed panel length instead of sizing automatically to content")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "fixedLength" })
                checked: root.cfg.fixedLength
                onToggled: root.cfg.fixedLength = checked
            }

            StepperRow {
                label: qsTr("Length percentage")
                subtext: qsTr("Length of the dock as a percentage of the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "length" })
                value: root.cfg.length
                from: 5
                to: 100
                stepSize: 5
                enabled: root.cfg.fixedLength
                opacity: enabled ? 1.0 : 0.5
                onMoved: v => root.cfg.length = v
            }

            StepperRow {
                label: qsTr("Dock size")
                subtext: qsTr("Thickness of the dock")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "size" })
                value: root.cfg.size
                from: 24
                to: 96
                stepSize: 2
                onMoved: v => root.cfg.size = v
            }

            StepperRow {
                label: qsTr("Floating distance")
                subtext: qsTr("Gap between the dock pill and the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "floatingMargin" })
                value: root.cfg.floatingMargin
                from: 0
                to: 48
                stepSize: 2
                onMoved: v => root.cfg.floatingMargin = v
            }

            StepperRow {
                label: qsTr("Inner padding")
                subtext: qsTr("Padding around icons inside the dock container")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "padding" })
                value: root.cfg.padding
                from: 0
                to: 32
                stepSize: 2
                onMoved: v => root.cfg.padding = v
            }

            StepperRow {
                label: qsTr("Item spacing")
                subtext: qsTr("Distance between adjacent icons")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "spacing" })
                value: root.cfg.spacing
                from: 2
                to: 24
                stepSize: 2
                onMoved: v => root.cfg.spacing = v
            }
        }
    }
}
