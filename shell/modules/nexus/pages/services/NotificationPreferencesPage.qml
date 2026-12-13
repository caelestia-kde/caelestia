import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> fullscreenItems: [
        MenuItem {
            text: qsTr("Off")
            icon: "notifications_off"
        },
        MenuItem {
            text: qsTr("On")
            icon: "notifications"
        }
    ]
    readonly property list<string> fullscreenValues: ["off", "on"]
    readonly property list<MenuItem> monitorItems: [
        MenuItem {
            text: qsTr("All screens")
            icon: "devices"
        },
        MenuItem {
            text: qsTr("Focused screen")
            icon: "desktop_windows"
        }
    ]
    readonly property list<string> monitorValues: ["all", "focused"]
    readonly property list<MenuItem> positionItems: [
        MenuItem {
            text: qsTr("Auto")
            icon: "auto_awesome"
        },
        MenuItem {
            text: qsTr("Top Left")
            icon: "north_west"
        },
        MenuItem {
            text: qsTr("Top Center")
            icon: "north"
        },
        MenuItem {
            text: qsTr("Top Right")
            icon: "north_east"
        },
        MenuItem {
            text: qsTr("Bottom Left")
            icon: "south_west"
        },
        MenuItem {
            text: qsTr("Bottom Center")
            icon: "south"
        },
        MenuItem {
            text: qsTr("Bottom Right")
            icon: "south_east"
        }
    ]
    readonly property list<string> positionValues: ["auto", "top-left", "top-center", "top-right", "bottom-left", "bottom-center", "bottom-right"]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).notifs : GlobalConfig.notifs

    title: qsTr("Notification Behavior")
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
            title: qsTr("Display")

            SelectRow {
                label: qsTr("Show popups in fullscreen")
                subtext: qsTr("Allow notifications over fullscreen apps")
                menuItems: root.fullscreenItems
                active: root.fullscreenItems[Math.max(0, root.fullscreenValues.indexOf(root.cfg.fullscreen))]
                onSelected: item => root.cfg.fullscreen = root.fullscreenValues[root.fullscreenItems.indexOf(item)]
            }

            SelectRow {
                label: qsTr("Display on screen")
                subtext: qsTr("Which screens show notification popups")
                menuItems: root.monitorItems
                active: root.monitorItems[Math.max(0, root.monitorValues.indexOf(root.cfg.monitor))]
                onSelected: item => root.cfg.monitor = root.monitorValues[root.monitorItems.indexOf(item)]
            }

            SelectRow {
                label: qsTr("Popup corner")
                subtext: qsTr("Where notification popups appear")
                menuItems: root.positionItems
                active: root.positionItems[Math.max(0, root.positionValues.indexOf(root.cfg.position))]
                onSelected: item => root.cfg.position = root.positionValues[root.positionItems.indexOf(item)]
            }
        }

        SettingsSection {
            title: qsTr("Behavior")

            ToggleRow {
                text: qsTr("Expire automatically")
                subtext: qsTr("Dismiss notifications after their timeout")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "expire" })
                checked: root.cfg.expire
                onToggled: root.cfg.expire = checked
            }

            ToggleRow {
                text: qsTr("Open notifications expanded")
                subtext: qsTr("Show notifications expanded by default")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "openExpanded" })
                checked: root.cfg.openExpanded
                onToggled: root.cfg.openExpanded = checked
            }

            ToggleRow {
                text: qsTr("Do not disturb while sharing")
                subtext: qsTr("Mute notifications while the screen is being shared or recorded")
                checked: GlobalConfig.utilities.toasts.dndWhileStreaming
                reset: ({
                    node: GlobalConfig.utilities.toasts,
                    setting: "dndWhileStreaming"
                })
                onToggled: GlobalConfig.utilities.toasts.dndWhileStreaming = checked
            }

            StepperRow {
                label: qsTr("Default timeout")
                subtext: qsTr("Seconds before a notification dismisses")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "defaultExpireTimeout" })
                value: root.cfg.defaultExpireTimeout / 1000
                from: 1
                to: 60
                stepSize: 1
                onMoved: value => root.cfg.defaultExpireTimeout = Math.round(value * 1000)
            }

            StepperRow {
                label: qsTr("Group preview count")
                subtext: qsTr("Notifications shown before a group collapses")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "groupPreviewNum" })
                value: root.cfg.groupPreviewNum
                from: 1
                to: 10
                stepSize: 1
                onMoved: value => root.cfg.groupPreviewNum = Math.round(value)
            }

            StepperRow {
                label: qsTr("Max popup notifications")
                subtext: qsTr("Only the newest popups are shown; the rest stay in the sidebar")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "maxPopups" })
                value: root.cfg.maxPopups
                from: 0
                to: 30
                stepSize: 1
                onMoved: value => root.cfg.maxPopups = Math.round(value)
            }

            StepperRow {
                label: qsTr("Max stored notifications")
                subtext: qsTr("Older notifications are dropped when the limit is reached")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "maxNotifs" })
                value: root.cfg.maxNotifs
                from: 20
                to: 2000
                stepSize: 50
                onMoved: value => root.cfg.maxNotifs = Math.round(value)
            }
        }

        SettingsSection {
            title: qsTr("Interaction")

            ToggleRow {
                text: qsTr("Click to activate")
                subtext: qsTr("Run the notification action or open its app on click")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "actionOnClick" })
                checked: root.cfg.actionOnClick
                onToggled: root.cfg.actionOnClick = checked
            }

            StepperRow {
                label: qsTr("Expand threshold")
                subtext: qsTr("Hover pixels before a docked notification expands")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "expandThreshold" })
                value: root.cfg.expandThreshold
                from: 5
                to: 100
                stepSize: 5
                onMoved: value => root.cfg.expandThreshold = Math.round(value)
            }

            StepperRow {
                label: qsTr("Fullscreen timeout")
                subtext: qsTr("Milliseconds a notification stays over a fullscreen app")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "fullscreenExpireTimeout" })
                value: root.cfg.fullscreenExpireTimeout / 1000
                from: 1
                to: 30
                stepSize: 1
                onMoved: value => root.cfg.fullscreenExpireTimeout = Math.round(value * 1000)
            }

            SliderRow {
                label: qsTr("Clear threshold")
                subtext: qsTr("Swipe distance before a notification is dismissed")
                valueLabel: Math.round(value * 100) + "%"
                value: root.cfg.clearThreshold
                onMoved: value => root.cfg.clearThreshold = value
            }
        }

        SettingsSection {
            title: qsTr("Related settings")

            RelatedRow {
                nState: root.nState
                pageKey: "audio"
                subPage: "notificationSilencing"
                icon: "notifications_off"
                label: qsTr("Muted notification apps")
                status: qsTr("Manage applications with disabled notifications or sounds")
            }
        }
    }
}
