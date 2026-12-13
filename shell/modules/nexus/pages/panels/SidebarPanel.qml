pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    property list<MenuItem> openTabItems: [
        MenuItem { text: qsTr("Last used") },
        MenuItem { text: qsTr("Notifications") },
        MenuItem { text: qsTr("AI Assistant") },
        MenuItem { text: qsTr("News") }
    ]
    property list<string> openTabValues: ["last", "notifications", "ai", "news"]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).sidebar : GlobalConfig.sidebar

    title: qsTr("Sidebar")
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
            title: qsTr("General")

            ToggleRow {
                text: qsTr("Enabled")
                subtext: qsTr("Show the sidebar at the edge of the screen")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enabled" })
                checked: Config.sidebar.enabled
                onToggled: root.cfg.enabled = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Show on hover")
                subtext: qsTr("Reveal when the pointer reaches the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showOnHover" })
                checked: Config.sidebar.showOnHover
                onToggled: root.cfg.showOnHover = checked
            }

            StepperRow {
                Layout.fillWidth: true
                enabled: Config.sidebar.showOnHover
                opacity: enabled ? 1 : 0.5
                label: qsTr("Hover threshold")
                subtext: qsTr("Span of the screen edge that opens the sidebar")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "minHoverThreshold" })
                value: Config.sidebar.minHoverThreshold
                from: 0
                to: 1080
                stepSize: 10
                onMoved: v => root.cfg.minHoverThreshold = v
            }

            StepperRow {
                Layout.fillWidth: true
                label: qsTr("Drag threshold")
                subtext: qsTr("Pixels dragged before the sidebar opens")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dragThreshold" })
                value: Config.sidebar.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => root.cfg.dragThreshold = v
            }

            StepperRow {
                Layout.fillWidth: true
                label: qsTr("Grab width")
                subtext: qsTr("Pixels of screen edge reserved for grabbing the sidebar")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "grabWidth" })
                value: Config.sidebar.grabWidth
                from: 1
                to: 100
                stepSize: 1
                onMoved: v => root.cfg.grabWidth = v
            }
        }

        SettingsSection {
            title: qsTr("Sidebar Tabs")

            SelectRow {
                label: qsTr("Open on")
                subtext: qsTr("Tab shown when the sidebar opens")
                menuItems: root.openTabItems
                active: {
                    const idx = root.openTabValues.indexOf(Config.sidebar.defaultTab);
                    return idx >= 0 ? root.openTabItems[idx] : root.openTabItems[0];
                }
                fallbackIcon: "tab"
                onSelected: item => root.cfg.defaultTab = root.openTabValues[root.openTabItems.indexOf(item)]
            }
        }
    }
}
