pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import M3Shapes
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> dashboardShapeItems: [
        MenuItem {
            property int value: MaterialShape.Circle

            text: qsTr("Circle")
        },
        MenuItem {
            property int value: MaterialShape.Square

            text: qsTr("Square")
        },
        MenuItem {
            property int value: MaterialShape.Pill

            text: qsTr("Pill")
        },
        MenuItem {
            property int value: MaterialShape.Diamond

            text: qsTr("Diamond")
        },
        MenuItem {
            property int value: MaterialShape.ClamShell

            text: qsTr("Clam Shell")
        },
        MenuItem {
            property int value: MaterialShape.Pentagon

            text: qsTr("Pentagon")
        },
        MenuItem {
            property int value: MaterialShape.Gem

            text: qsTr("Gem")
        },
        MenuItem {
            property int value: MaterialShape.Cookie4Sided

            text: qsTr("Cookie 4-Sided")
        },
        MenuItem {
            property int value: MaterialShape.Cookie6Sided

            text: qsTr("Cookie 6-Sided")
        },
        MenuItem {
            property int value: MaterialShape.Cookie7Sided

            text: qsTr("Cookie 7-Sided")
        },
        MenuItem {
            property int value: MaterialShape.Cookie9Sided

            text: qsTr("Cookie 9-Sided")
        },
        MenuItem {
            property int value: MaterialShape.Cookie12Sided

            text: qsTr("Cookie 12-Sided")
        }
    ]

    readonly property list<MenuItem> mediaVisualItems: [
        MenuItem {
            property int value: DashboardMediaVisual.None

            text: qsTr("None")
        },
        MenuItem {
            property int value: DashboardMediaVisual.Media

            text: qsTr("Custom media")
        },
        MenuItem {
            property int value: DashboardMediaVisual.Shapes

            text: qsTr("Shapes")
        },
        MenuItem {
            property int value: DashboardMediaVisual.Vinyl

            text: qsTr("Vinyl")
        }
    ]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).dashboard : GlobalConfig.dashboard

    title: qsTr("Dashboard")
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
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enabled" })
                checked: root.cfg.enabled
                onToggled: root.cfg.enabled = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Show on hover")
                subtext: qsTr("Reveal when the cursor reaches the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showOnHover" })
                checked: root.cfg.showOnHover
                onToggled: root.cfg.showOnHover = checked
            }

            StepperRow {
                label: qsTr("Hover trigger depth")
                subtext: qsTr("Distance in from the screen edge that opens the dashboard")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverThickness" })
                value: root.cfg.hoverThickness
                from: 1
                to: 100
                stepSize: 1
                onMoved: v => root.cfg.hoverThickness = v
            }

            StepperRow {
                label: qsTr("Hover trigger width")
                subtext: qsTr("How much of the top edge opens the dashboard, as a percentage of its width")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverWidth" })
                value: root.cfg.hoverWidth
                from: 10
                to: 100
                stepSize: 5
                onMoved: v => root.cfg.hoverWidth = v
            }

            StepperRow {
                label: qsTr("Drag threshold")
                subtext: qsTr("Pixels dragged before the dashboard opens")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dragThreshold" })
                value: root.cfg.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => root.cfg.dragThreshold = v
            }
        }

        SettingsSection {
            title: qsTr("Tabs")

            MultiTabRow {
                id: tabsRow

                icon: "tab"
                label: qsTr("Tab settings")
                subtext: qsTr("Visibility and options for configurable dashboard tabs")
                showReset: true
                tabs: [
                    { id: "dash", label: qsTr("Dash"), icon: "dashboard", config: root.cfg, globalConfig: root.cfg },
                    { id: "media", label: qsTr("Media"), icon: "music_note", config: root.cfg, globalConfig: root.cfg },
                    { id: "performance", label: qsTr("Performance"), icon: "monitoring", config: root.cfg, globalConfig: root.cfg }
                ]
                resetProperties: [
                    { dash: "showDashboard", media: "showMedia", performance: "showPerformance" },
                    { tab: "dash", prop: "profilePicShape" },
                    { tab: "dash", prop: "showClockSeconds" },
                    { tab: "dash", prop: "mediaVisual" },
                    { tab: "dash", prop: "colorizeMediaGif" },
                    { tab: "dash", node: Config.paths, globalNode: GlobalConfig.paths, prop: "mediaGif" },
                    { tab: "media", prop: "ambientColor" },
                    { tab: "media", prop: "ambientOpacity" },
                    { tab: "media", prop: "mediaUpdateInterval" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showBattery" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showGpu" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showCpu" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showMemory" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showStorage" },
                    { tab: "performance", node: root.cfg.performance, globalNode: root.cfg.performance, prop: "showNetwork" },
                    { tab: "performance", prop: "resourceUpdateInterval" }
                ]

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: tabsRow.activeTab === "dash"
                    spacing: Tokens.spacing.extraSmall

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Enable Tab")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showDashboard" })
                        checked: root.cfg.showDashboard
                        onToggled: root.cfg.showDashboard = checked
                    }

                    SelectRow {
                        Layout.fillWidth: true
                        label: qsTr("Profile picture shape")
                        fallbackIcon: "person"
                        fallbackText: qsTr("Pill")
                        active: {
                            for (let i = 0; i < dashboardShapeItems.length; i++) {
                                if (dashboardShapeItems[i].value === root.cfg.profilePicShape)
                                    return dashboardShapeItems[i];
                            }
                            return dashboardShapeItems[0];
                        }
                        menuItems: dashboardShapeItems
                        onSelected: item => {
                            root.cfg.profilePicShape = item.value;
                        }
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Show clock seconds")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showClockSeconds" })
                        checked: root.cfg.showClockSeconds
                        onToggled: root.cfg.showClockSeconds = checked
                    }

                    SelectRow {
                        Layout.fillWidth: true
                        label: qsTr("Media player flair")
                        fallbackIcon: "music_note"
                        fallbackText: qsTr("Custom media")
                        menuItems: root.mediaVisualItems
                        active: {
                            for (let i = 0; i < root.mediaVisualItems.length; i++) {
                                if (root.mediaVisualItems[i].value === root.cfg.mediaVisual)
                                    return root.mediaVisualItems[i];
                            }
                            return root.mediaVisualItems[1];
                        }
                        onSelected: item => {
                            root.cfg.mediaVisual = item.value;
                            GlobalConfig.save();
                        }
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        visible: root.cfg.mediaVisual === DashboardMediaVisual.Media
                        text: qsTr("Recolor custom media")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "colorizeMediaGif" })
                        checked: root.cfg.colorizeMediaGif
                        onToggled: root.cfg.colorizeMediaGif = checked
                    }

                    NavRow {
                        Layout.fillWidth: true
                        visible: root.cfg.mediaVisual === DashboardMediaVisual.Media
                        icon: "perm_media"
                        label: qsTr("Media file")
                        status: Config.paths.mediaGif ? Config.paths.mediaGif.split("/").pop() : qsTr("Select a media file...")
                        reset: ({ node: GlobalConfig.paths, setting: "mediaGif" })
                        onClicked: mediaGifDialog.open()

                        FileDialog {
                            id: mediaGifDialog

                            title: qsTr("Media file")
                            filterLabel: qsTr("Media files (Images, GIFs, Videos)")
                            filters: [...Images.validImageExtensions, ...Images.validVideoExtensions]
                            onAccepted: path => {
                                GlobalConfig.paths.mediaGif = path;
                                GlobalConfig.save();
                            }
                        }
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Welcome message")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showKdeSplash" })
                        checked: root.cfg.showKdeSplash
                        onToggled: root.cfg.showKdeSplash = checked
                    }

                    TextFieldRow {
                        Layout.fillWidth: true
                        visible: root.cfg.showKdeSplash
                        label: qsTr("Welcome message text")
                        placeholderText: qsTr("Blank for default")
                        value: root.cfg.welcomeMessage
                        onEditingFinished: text => {
                            root.cfg.welcomeMessage = text;
                            GlobalConfig.save();
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: tabsRow.activeTab === "media"
                    spacing: Tokens.spacing.extraSmall

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Enable Tab")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showMedia" })
                        checked: root.cfg.showMedia
                        onToggled: root.cfg.showMedia = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: !Colours.light ? qsTr("Ambient color glow") : qsTr("Ambient color glow unavailable in light mode")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "ambientColor" })
                        checked: root.cfg.ambientColor
                        enabled: !Colours.light
                        onToggled: root.cfg.ambientColor = checked
                    }

                    StepperRow {
                        label: qsTr("Glow opacity")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "ambientOpacity" })
                        value: root.cfg.ambientOpacity
                        from: 0
                        to: 1
                        stepSize: 0.05
                        enabled: root.cfg.ambientColor && !Colours.light
                        opacity: enabled ? 1 : 0.5
                        onMoved: v => root.cfg.ambientOpacity = v
                    }

                    StepperRow {
                        label: qsTr("Update interval")
                        subtext: qsTr("Milliseconds")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "mediaUpdateInterval" })
                        value: root.cfg.mediaUpdateInterval
                        from: 100
                        to: 2000
                        stepSize: 50
                        onMoved: v => root.cfg.mediaUpdateInterval = v
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: tabsRow.activeTab === "performance"
                    spacing: Tokens.spacing.extraSmall

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Enable Tab")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showPerformance" })
                        checked: root.cfg.showPerformance
                        onToggled: root.cfg.showPerformance = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Battery")
                        reset: ({ node: root.cfg.performance, setting: "showBattery" })
                        checked: root.cfg.performance.showBattery
                        onToggled: root.cfg.performance.showBattery = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("GPU")
                        reset: ({ node: root.cfg.performance, setting: "showGpu" })
                        checked: root.cfg.performance.showGpu
                        onToggled: root.cfg.performance.showGpu = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("CPU")
                        reset: ({ node: root.cfg.performance, setting: "showCpu" })
                        checked: root.cfg.performance.showCpu
                        onToggled: root.cfg.performance.showCpu = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Memory")
                        reset: ({ node: root.cfg.performance, setting: "showMemory" })
                        checked: root.cfg.performance.showMemory
                        onToggled: root.cfg.performance.showMemory = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Storage")
                        reset: ({ node: root.cfg.performance, setting: "showStorage" })
                        checked: root.cfg.performance.showStorage
                        onToggled: root.cfg.performance.showStorage = checked
                    }

                    ToggleRow {
                        Layout.fillWidth: true
                        text: qsTr("Network")
                        reset: ({ node: root.cfg.performance, setting: "showNetwork" })
                        checked: root.cfg.performance.showNetwork
                        onToggled: root.cfg.performance.showNetwork = checked
                    }

                    StepperRow {
                        label: qsTr("Update interval")
                        subtext: qsTr("Seconds")
                        reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "resourceUpdateInterval" })
                        value: root.cfg.resourceUpdateInterval / 1000
                        from: 0.5
                        to: 10
                        stepSize: 0.5
                        onMoved: v => root.cfg.resourceUpdateInterval = Math.round(v * 1000)
                    }
                }
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Weather")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showWeather" })
                checked: root.cfg.showWeather
                onToggled: root.cfg.showWeather = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Notes")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showNotes" })
                checked: root.cfg.showNotes
                onToggled: root.cfg.showNotes = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Terminal")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showTerminal" })
                checked: root.cfg.showTerminal
                onToggled: root.cfg.showTerminal = checked
            }
        }
    }
}
