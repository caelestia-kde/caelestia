pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> layoutTypeItems: [
        MenuItem {
            property int value: 0

            text: qsTr("KDE Grid")
        },
        MenuItem {
            property int value: 1

            text: qsTr("GNOME Grid")
        }
    ]

    readonly property list<MenuItem> easingTypeItems: [
        MenuItem {
            property int value: 0

            text: qsTr("Linear")
        },
        MenuItem {
            property int value: 2

            text: qsTr("Quadratic Out")
        },
        MenuItem {
            property int value: 3

            text: qsTr("Quadratic In-Out")
        },
        MenuItem {
            property int value: 6

            text: qsTr("Cubic Out")
        },
        MenuItem {
            property int value: 10

            text: qsTr("Quartic Out")
        },
        MenuItem {
            property int value: 14

            text: qsTr("Quintic Out")
        },
        MenuItem {
            property int value: 18

            text: qsTr("Sine Out")
        },
        MenuItem {
            property int value: 22

            text: qsTr("Exponential Out")
        },
        MenuItem {
            property int value: 26

            text: qsTr("Circular Out")
        },
        MenuItem {
            property int value: 30

            text: qsTr("Elastic Out")
        },
        MenuItem {
            property int value: 33

            text: qsTr("Back In")
        },
        MenuItem {
            property int value: 34

            text: qsTr("Back Out")
        },
        MenuItem {
            property int value: 38

            text: qsTr("Bounce Out")
        }
    ]

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).overview : GlobalConfig.overview

    title: qsTr("Overview")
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
            title: qsTr("Activation")

            ToggleRow {
                text: qsTr("Enable overview")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enabled" })
                checked: root.cfg.enabled
                onToggled: root.cfg.enabled = checked
            }
            ToggleRow {
                text: qsTr("Show on hover")
                subtext: qsTr("Open overview by hovering a corner instead of dragging")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "showOnHover" })
                checked: root.cfg.showOnHover
                onToggled: root.cfg.showOnHover = checked
            }
            StepperRow {
                label: qsTr("Trigger area size")
                last: root.cfg.showOnHover
                subtext: qsTr("Size of the corner activation areas in pixels")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverThickness" })
                value: root.cfg.hoverThickness
                from: 1
                to: 100
                stepSize: 1
                onMoved: v => root.cfg.hoverThickness = v
                visible: root.cfg.showOnHover
            }
            StepperRow {
                last: !root.cfg.showOnHover
                label: qsTr("Drag threshold")
                subtext: qsTr("Distance to drag from corner to open overview")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "dragThreshold" })
                value: root.cfg.dragThreshold
                from: 10
                to: 200
                stepSize: 5
                onMoved: v => root.cfg.dragThreshold = v
                visible: !root.cfg.showOnHover
            }
        }

        SettingsSection {
            title: qsTr("Corners")

            ToggleRow {
                text: qsTr("Top-Left corner")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverTopLeft" })
                checked: root.cfg.hoverTopLeft
                onToggled: root.cfg.hoverTopLeft = checked
            }
            ToggleRow {
                text: qsTr("Top-Right corner")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverTopRight" })
                checked: root.cfg.hoverTopRight
                onToggled: root.cfg.hoverTopRight = checked
            }
            ToggleRow {
                text: qsTr("Bottom-Left corner")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverBottomLeft" })
                checked: root.cfg.hoverBottomLeft
                onToggled: root.cfg.hoverBottomLeft = checked
            }
            ToggleRow {
                text: qsTr("Bottom-Right corner")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "hoverBottomRight" })
                checked: root.cfg.hoverBottomRight
                onToggled: root.cfg.hoverBottomRight = checked
            }
        }

        SettingsSection {
            title: qsTr("Behavior")

            SelectRow {
                label: qsTr("Window layout style")
                subtext: qsTr("How window previews are arranged")
                fallbackIcon: "grid_view"
                fallbackText: qsTr("GNOME Grid")
                active: {
                    for (let i = 0; i < layoutTypeItems.length; i++) {
                        if (layoutTypeItems[i].value === root.cfg.layoutType)
                            return layoutTypeItems[i];
                    }
                    return layoutTypeItems[1];
                }
                menuItems: layoutTypeItems
                onSelected: item => {
                    root.cfg.layoutType = item.value
                }
            }
            ToggleRow {
                text: qsTr("Disable wallpaper blur")
                subtext: qsTr("Do not blur the background wallpaper when opening overview")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "disableWallpaperBlur" })
                checked: root.cfg.disableWallpaperBlur
                onToggled: root.cfg.disableWallpaperBlur = checked
            }
            ToggleRow {
                text: qsTr("Enable overview blur")
                subtext: qsTr("Blur the overview wallpaper")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "enableOverviewBlur" })
                checked: root.cfg.enableOverviewBlur
                onToggled: root.cfg.enableOverviewBlur = checked
            }
            ToggleRow {
                text: qsTr("Ambient color mode")
                subtext: Colours.light ? qsTr("Ambient glow is unavailable in light mode") : qsTr("Ambient light glow in window info panel")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "ambientColor" })
                checked: root.cfg.ambientColor
                enabled: !Colours.light
                onToggled: root.cfg.ambientColor = checked
            }
            StepperRow {
                label: qsTr("Ambient glow opacity")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "ambientOpacity" })
                value: root.cfg.ambientOpacity
                from: 0
                to: 1
                stepSize: 0.05
                enabled: root.cfg.ambientColor && !Colours.light
                opacity: enabled ? 1 : 0.5
                onMoved: v => root.cfg.ambientOpacity = v
            }
        }

        SettingsSection {
            title: qsTr("Animations")

            SelectRow {
                label: qsTr("Animation easing type")
                subtext: qsTr("Choose the easing curve for overview animations")
                fallbackIcon: "animation"
                fallbackText: qsTr("Back In")
                active: {
                    for (let i = 0; i < easingTypeItems.length; i++) {
                        if (easingTypeItems[i].value === root.cfg.easingType)
                            return easingTypeItems[i];
                    }
                    return easingTypeItems[10];
                }
                menuItems: easingTypeItems
                onSelected: item => {
                    root.cfg.easingType = item.value
                }
            }
            StepperRow {
                label: qsTr("Base duration")
                subtext: qsTr("Base duration for overview opening/closing in milliseconds")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "baseDuration" })
                value: root.cfg.baseDuration
                from: 100
                to: 1000
                stepSize: 50
                onMoved: v => root.cfg.baseDuration = v
            }
            StepperRow {
                label: qsTr("Blob scale speed")
                subtext: qsTr("Scaling speed modifier for background blobs")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "blobScaleSpeed" })
                value: root.cfg.blobScaleSpeed
                from: 0.1
                to: 5.0
                stepSize: 0.1
                onMoved: v => root.cfg.blobScaleSpeed = v
            }
            StepperRow {
                label: qsTr("Wallpaper fade speed")
                subtext: qsTr("Fade speed modifier for the wallpaper")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "wallpaperFadeSpeed" })
                value: root.cfg.wallpaperFadeSpeed
                from: 0.1
                to: 5.0
                stepSize: 0.1
                onMoved: v => root.cfg.wallpaperFadeSpeed = v
            }
            StepperRow {
                label: qsTr("Grid fade speed")
                subtext: qsTr("How fast the window grid fades")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "gridFadeSpeed" })
                value: root.cfg.gridFadeSpeed
                from: 0.1
                to: 5.0
                stepSize: 0.1
                onMoved: v => root.cfg.gridFadeSpeed = v
            }
        }
    }
}
