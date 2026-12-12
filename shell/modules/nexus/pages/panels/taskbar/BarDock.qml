pragma ComponentBehavior: Bound

import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls
import qs.utils
import qs.modules.bar
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> launchingStyleItems: DockSharedSettings.launchingStyleItems

    readonly property list<MenuItem> windowGroupingItems: DockSharedSettings.windowGroupingItems

    title: qsTr("Dock")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        SettingsSection {
            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Enable component")
                checked: BarPlacements.placementOf("dock") !== "off"
                // Custom reset: enabled state lives in bar.entries, default is true
                reset: ({
                    customGet: () => BarPlacements.placementOf("dock") !== "off",
                    customDef: true,
                    customSet: v => BarPlacements.setShown("dock", v)
                })
                onToggled: BarPlacements.setShown("dock", checked)
            }

            StepperRow {
                Layout.fillWidth: true
                label: qsTr("Icon size")
                subtext: qsTr("Size of app icons in the dock; a tile never grows past the bar, so raise the bar scale for more room")
                reset: ({ node: GlobalConfig.bar.dock, setting: "iconSize" })
                value: Config.bar.dock.iconSize
                from: 20
                to: Math.max(20, Math.round(Tokens.sizes.bar.innerWidth * (Config.bar.scale < 1 ? Math.sqrt(Math.max(0.1, Config.bar.scale)) : Config.bar.scale)))
                stepSize: 2
                onMoved: v => GlobalConfig.bar.dock.iconSize = v
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Background")
                subtext: qsTr("Render a solid background behind the dock")
                reset: ({ node: GlobalConfig.bar.dock, setting: "background" })
                checked: Config.bar.dock.background
                onToggled: GlobalConfig.bar.dock.background = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Launcher button")
                subtext: qsTr("Pin a launcher tile to the start of the dock")
                reset: ({ node: GlobalConfig.bar.dock, setting: "showLauncher" })
                checked: Config.bar.dock.showLauncher
                onToggled: GlobalConfig.bar.dock.showLauncher = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Magnify on hover")
                subtext: qsTr("Grow the icons under the pointer, like the floating dock")
                reset: ({ node: GlobalConfig.bar.dock, setting: "magnification" })
                checked: Config.bar.dock.magnification
                onToggled: GlobalConfig.bar.dock.magnification = checked
            }

            StepperRow {
                Layout.fillWidth: true
                label: qsTr("Maximum magnification")
                subtext: qsTr("Peak scale multiplier for hovered dock icons")
                reset: ({ node: GlobalConfig.bar.dock, setting: "maxMagnification" })
                value: Config.bar.dock.maxMagnification
                from: 1.1
                to: 1.8
                stepSize: 0.05
                enabled: Config.bar.dock.magnification
                opacity: enabled ? 1.0 : 0.5
                onMoved: v => GlobalConfig.bar.dock.maxMagnification = v
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Recolor icons")
                subtext: qsTr("Recolor application icons using the system theme")
                reset: ({ node: GlobalConfig.bar.dock, setting: "recolourIcons" })
                checked: Config.bar.dock.recolourIcons
                onToggled: GlobalConfig.bar.dock.recolourIcons = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Show app badges")
                subtext: qsTr("Show the badge count, progress, and urgency an app publishes on its icon")
                reset: ({ node: GlobalConfig.bar.dock, setting: "showBadges" })
                checked: Config.bar.dock.showBadges
                onToggled: GlobalConfig.bar.dock.showBadges = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Filter by current virtual desktop")
                subtext: qsTr("Only show applications and windows belonging to the active virtual desktop")
                reset: ({ node: GlobalConfig.bar.dock, setting: "currentDesktopOnly" })
                checked: Config.bar.dock.currentDesktopOnly
                onToggled: GlobalConfig.bar.dock.currentDesktopOnly = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Show apps from all monitors")
                subtext: qsTr("List open windows from every monitor in this dock, instead of only the ones on its own monitor")
                reset: ({ node: GlobalConfig.bar.dock, setting: "allMonitors" })
                checked: Config.bar.dock.allMonitors
                onToggled: GlobalConfig.bar.dock.allMonitors = checked
            }

            SelectRow {
                Layout.fillWidth: true
                label: qsTr("Launch animation style")
                subtext: qsTr("Animation or indicator style when an application is launching")
                menuItems: root.launchingStyleItems
                active: {
                    for (let i = 0; i < root.launchingStyleItems.length; i++) {
                        if (root.launchingStyleItems[i].value === (Config.bar.dock.launchingStyle || "circle"))
                        return root.launchingStyleItems[i];
                    }
                    return root.launchingStyleItems[0];
                }
                fallbackIcon: "motion_photos_on"
                onSelected: item => GlobalConfig.bar.dock.launchingStyle = item.value
            }

            SelectRow {
                Layout.fillWidth: true
                label: qsTr("Window grouping")
                subtext: qsTr("Whether an app's windows share one icon, put only the first window on the pinned icon, or each get their own")
                active: Config.bar.dock.windowGrouping === DockWindowGrouping.Ungrouped ? root.windowGroupingItems[2] : Config.bar.dock.windowGrouping === DockWindowGrouping.PinnedFirst ? root.windowGroupingItems[1] : root.windowGroupingItems[0]
                menuItems: root.windowGroupingItems
                onSelected: item => GlobalConfig.bar.dock.windowGrouping = item.value
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Preview on hover")
                subtext: qsTr("Show the window list when hovering an app icon; off keeps it behind the right-click menu")
                reset: ({ node: GlobalConfig.bar.dock, setting: "previewOnHover" })
                checked: Config.bar.dock.previewOnHover
                onToggled: GlobalConfig.bar.dock.previewOnHover = checked
            }

            ToggleRow {
                Layout.fillWidth: true
                text: qsTr("Preview window on desktop")
                subtext: qsTr("Highlight and show the window itself on the workspace while hovering over dock previews")
                reset: ({ node: GlobalConfig.bar.dock, setting: "previewOnDesktop" })
                checked: Config.bar.dock.previewOnDesktop
                onToggled: GlobalConfig.bar.dock.previewOnDesktop = checked
            }
        }

        DockLabelsSection {
            config: Config.bar.dock
            globalConfig: GlobalConfig.bar.dock
        }
    }
}
