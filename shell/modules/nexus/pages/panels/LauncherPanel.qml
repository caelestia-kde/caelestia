pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtCore
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.utils
import qs.modules.launcher.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> browseLayoutItems: [
        MenuItem {
            property int value: LauncherBrowseLayout.Default

            text: qsTr("Default")
        },
        MenuItem {
            property int value: LauncherBrowseLayout.Simple

            text: qsTr("Simple")
        },
        MenuItem {
            property int value: LauncherBrowseLayout.Compact

            text: qsTr("Compact")
        }
    ]

    readonly property list<MenuItem> styleItems: [
        MenuItem {
            property string value: "classic"

            text: qsTr("Classic")
        },
        MenuItem {
            property string value: "modern"

            text: qsTr("Modern")
        }
    ]

    readonly property list<MenuItem> nameOverflowItems: [
        MenuItem {
            property int value: LauncherNameOverflow.Tooltip

            text: qsTr("Tooltip")
        },
        MenuItem {
            property int value: LauncherNameOverflow.Shrink

            text: qsTr("Shrink icon")
        },
        MenuItem {
            property int value: LauncherNameOverflow.Flip

            text: qsTr("Flip icon")
        }
    ]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).launcher : GlobalConfig.launcher

    title: qsTr("Launcher")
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
                text: qsTr("Open at OS logo")
                subtext: qsTr("Open the launcher anchored to the OS logo button position")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "openAtOsLogo" })
                checked: root.cfg.openAtOsLogo
                onToggled: root.cfg.openAtOsLogo = checked
            }

            SelectRow {
                label: qsTr("Launcher style")
                subtext: qsTr("Modern adds an avatar header, sort controls and a power menu at the top")
                active: root.styleItems.find(item => item.value === Style.launcherStyle) ?? root.styleItems[0]
                menuItems: root.styleItems
                onSelected: item => Style.setLauncherStyle(item.value)
            }

            NavRow {
                icon: "account_circle"
                label: qsTr("Custom avatar")
                enabled: Style.launcherStyle === "modern"
                opacity: enabled ? 1 : 0.4
                status: Style.avatarPath !== "" ? Style.avatarPath : (enabled ? qsTr("Using your profile picture") : qsTr("Only used by the modern launcher style"))
                onClicked: customAvatarDialog.open()

                FileDialog {
                    id: customAvatarDialog

                    title: qsTr("Custom avatar")
                    filterLabel: qsTr("Image files")
                    filters: Images.validImageExtensions
                    onAccepted: path => {
                        Style.setAvatarPath(path);
                    }
                }
            }

            NavRow {
                visible: Style.avatarPath !== ""
                icon: "restart_alt"
                label: qsTr("Reset custom avatar")
                status: qsTr("Go back to your profile picture")
                onClicked: Style.setAvatarPath("")
            }

            ToggleRow {
                text: qsTr("Alternative logo")
                subtext: qsTr("Use the Caelestia logo or a custom image instead of your distribution's logo")
                checked: GlobalConfig.general.logo !== ""
                reset: ({
                    customGet: () => GlobalConfig.general.logo !== "",
                    customDef: false,
                    customSet: v => GlobalConfig.general.logo = v ? "caelestia" : ""
                })
                onToggled: {
                    if (checked) {
                        if (GlobalConfig.general.logo === "") {
                            GlobalConfig.general.logo = "caelestia";
                        }
                    } else {
                        GlobalConfig.general.logo = "";
                    }
                }
            }

            NavRow {
                visible: GlobalConfig.general.logo !== ""
                icon: "image"
                label: qsTr("Pick custom logo")
                status: GlobalConfig.general.logo.includes("/") ? GlobalConfig.general.logo : qsTr("Select an image from your local files")
                onClicked: customLogoDialog.open()

                FileDialog {
                    id: customLogoDialog

                    title: qsTr("Custom logo")
                    filterLabel: qsTr("Image files")
                    filters: Images.validImageExtensions
                    onAccepted: path => {
                        GlobalConfig.general.logo = path;
                    }
                }
            }

            NavRow {
                visible: GlobalConfig.general.logo !== ""
                icon: "palette"
                label: qsTr("KDE icon")
                status: GlobalConfig.general.logo && GlobalConfig.general.logo !== "caelestia" && !GlobalConfig.general.logo.includes("/") ? GlobalConfig.general.logo : qsTr("Pick an icon from your system theme")
                onClicked: kdeIconProcess.running = true

                Process {
                    id: kdeIconProcess

                    command: ["kdialog", "--geticon", "Select Icon"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            let res = text.trim();
                            if (res) {
                                GlobalConfig.general.logo = res;
                            }
                        }
                    }
                }
            }

            ToggleRow {
                visible: GlobalConfig.general.logo !== "" && GlobalConfig.general.logo !== "caelestia"
                text: qsTr("Tint custom logo")
                subtext: qsTr("Apply the Material You accent color to your custom logo")
                checked: SysInfo.recolourCustomLogo
                // Custom reset: Qt Settings property, not a config node
                reset: ({
                    customGet: () => SysInfo.recolourCustomLogo,
                    customDef: false,
                    customSet: v => SysInfo.recolourCustomLogo = v
                })
                onToggled: SysInfo.recolourCustomLogo = checked
            }

            StepperRow {
                visible: GlobalConfig.general.logo !== "" && GlobalConfig.general.logo !== "caelestia"
                label: qsTr("Logo size")
                value: SysInfo.customLogoSize
                // Custom reset: Qt Settings property, not a config node
                reset: ({
                    customGet: () => SysInfo.customLogoSize,
                    customDef: 100,
                    customSet: v => SysInfo.customLogoSize = v
                })
                from: 50
                to: 200
                stepSize: 10
                onMoved: v => SysInfo.customLogoSize = v
            }

            ToggleRow {
                text: qsTr("Show on hover")
                subtext: qsTr("Reveal when the cursor reaches the screen edge")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showOnHover" })
                checked: root.cfg.showOnHover
                onToggled: root.cfg.showOnHover = checked
            }
        }

        SettingsSection {
            title: qsTr("Display")

            ToggleRow {
                text: qsTr("Browse apps when search is empty")
                subtext: qsTr("Show the categorized app grid in the launcher when the search field is empty")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showBrowseOnEmpty" })
                checked: root.cfg.showBrowseOnEmpty
                onToggled: root.cfg.showBrowseOnEmpty = checked
            }

            ToggleRow {
                text: qsTr("Search the system with KRunner")
                subtext: qsTr("See system-wide results without typing >search.")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "krunnerInSearch" })
                checked: root.cfg.krunnerInSearch
                onToggled: root.cfg.krunnerInSearch = checked
            }

            SelectRow {
                label: qsTr("App browser layout")
                subtext: qsTr("Default groups apps by category, Simple shows one flat grid, and Compact lists them in rows");
                active: root.browseLayoutItems.find(item => item.value === root.cfg.browseLayout) ?? root.browseLayoutItems[0]
                menuItems: root.browseLayoutItems
                onSelected: item => root.cfg.browseLayout = item.value
            }

            SelectRow {
                label: qsTr("Truncated app names")
                subtext: qsTr("Tooltip shows the full name on hover, Shrink icon makes room for more lines, and Flip icon turns the tile over")
                active: root.nameOverflowItems.find(item => item.value === root.cfg.nameOverflow) ?? root.nameOverflowItems[0]
                menuItems: root.nameOverflowItems
                onSelected: item => root.cfg.nameOverflow = item.value
            }

            ToggleRow {
                text: qsTr("Show power menu")
                subtext: qsTr("Shutdown, sleep, logout, and restart from the launcher")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showPowerMenu" })
                checked: root.cfg.showPowerMenu
                onToggled: root.cfg.showPowerMenu = checked
            }

            StepperRow {
                label: qsTr("Max items shown")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "maxShown" })
                value: root.cfg.maxShown
                from: 1
                to: 20
                stepSize: 1
                onMoved: v => root.cfg.maxShown = v
            }

            StepperRow {
                label: qsTr("Max wallpapers")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "maxWallpapers" })
                value: root.cfg.maxWallpapers
                from: 1
                to: 30
                stepSize: 1
                onMoved: v => root.cfg.maxWallpapers = v
            }

            StepperRow {
                label: qsTr("Hover trigger depth")
                subtext: qsTr("Distance in from the screen edge that opens the launcher")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverThickness" })
                value: root.cfg.hoverThickness
                from: 1
                to: 100
                stepSize: 1
                onMoved: v => root.cfg.hoverThickness = v
            }

            StepperRow {
                label: qsTr("Hover trigger width")
                subtext: qsTr("How much of the bottom edge opens the launcher, as a percentage of its width")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverWidth" })
                value: root.cfg.hoverWidth
                from: 10
                to: 100
                stepSize: 5
                onMoved: v => root.cfg.hoverWidth = v
            }

            StepperRow {
                label: qsTr("Drag threshold")
                subtext: qsTr("Pixels dragged before the launcher opens")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dragThreshold" })
                value: root.cfg.dragThreshold
                from: 0
                to: 200
                stepSize: 5
                onMoved: v => root.cfg.dragThreshold = v
            }
        }

        SettingsSection {
            title: qsTr("Behavior")

            ToggleRow {
                text: qsTr("Vim keybinds")
                subtext: qsTr("Navigate results with Ctrl+hjkl")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "vimKeybinds" })
                checked: root.cfg.vimKeybinds
                onToggled: root.cfg.vimKeybinds = checked
            }

            ToggleRow {
                text: qsTr("Enable dangerous actions")
                subtext: qsTr("Allow actions that shut down or log out")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enableDangerousActions" })
                checked: root.cfg.enableDangerousActions
                onToggled: root.cfg.enableDangerousActions = checked
            }
        }

        SettingsSection {
            title: qsTr("Fuzzy search")

            ToggleRow {
                text: qsTr("Apps")
                reset: ({ node: root.cfg.useFuzzy, setting: "apps" })
                checked: root.cfg.useFuzzy.apps
                onToggled: root.cfg.useFuzzy.apps = checked
            }

            ToggleRow {
                text: qsTr("Actions")
                reset: ({ node: root.cfg.useFuzzy, setting: "actions" })
                checked: root.cfg.useFuzzy.actions
                onToggled: root.cfg.useFuzzy.actions = checked
            }

            ToggleRow {
                text: qsTr("Schemes")
                reset: ({ node: root.cfg.useFuzzy, setting: "schemes" })
                checked: root.cfg.useFuzzy.schemes
                onToggled: root.cfg.useFuzzy.schemes = checked
            }

            ToggleRow {
                text: qsTr("Variants")
                reset: ({ node: root.cfg.useFuzzy, setting: "variants" })
                checked: root.cfg.useFuzzy.variants
                onToggled: root.cfg.useFuzzy.variants = checked
            }

            ToggleRow {
                text: qsTr("Wallpapers")
                reset: ({ node: root.cfg.useFuzzy, setting: "wallpapers" })
                checked: root.cfg.useFuzzy.wallpapers
                onToggled: root.cfg.useFuzzy.wallpapers = checked
            }
        }
    }
}
