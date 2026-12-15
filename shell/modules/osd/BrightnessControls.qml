pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQml
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root

    property var monitor

    function brightnessIcon(value: real): string {
        if (value <= 0.2)
            return "brightness_low";
        if (value >= 0.8)
            return "brightness_high";
        return "brightness_medium";
    }

    implicitWidth: Tokens.sizes.osd.sliderWidth
    spacing: Math.floor(Tokens.spacing.extraSmall / 2)

    StyledRect {
        id: brightnessCapsule

        Layout.fillWidth: true
        implicitHeight: Tokens.sizes.osd.sliderHeight
        color: Colours.layer(Colours.palette.m3surfaceContainer, 2)
        topLeftRadius: Tokens.rounding.full
        topRightRadius: Tokens.rounding.full
        bottomLeftRadius: Tokens.rounding.medium / 2
        bottomRightRadius: Tokens.rounding.medium / 2

        CustomMouseArea {
            function onWheel(event: WheelEvent) {
                if (!root.monitor)
                    return;
                if (event.angleDelta.y > 0)
                    root.monitor.stepBrightness(GlobalConfig.services.brightnessIncrement);
                else if (event.angleDelta.y < 0)
                    root.monitor.stepBrightness(-GlobalConfig.services.brightnessIncrement);
            }

            anchors.fill: parent

            FilledSlider {
                anchors.fill: parent

                trackColour: "transparent"
                bottomRadius: Tokens.rounding.medium / 2
                icon: root.brightnessIcon(value)
                value: root.monitor?.brightness ?? 0
                animationMode: Config.osd.sliderAnimation
                onMoved: root.monitor?.setBrightness(value)
            }
        }
    }

    StyledRect {
        id: themeButton

        property bool hovered: themeState.containsMouse

        Layout.fillWidth: true
        implicitHeight: Tokens.sizes.osd.sliderWidth
        color: Colours.palette.m3inverseSurface
        topLeftRadius: Tokens.rounding.medium / 2
        topRightRadius: Tokens.rounding.medium / 2
        bottomLeftRadius: Tokens.rounding.medium / 2
        bottomRightRadius: Tokens.rounding.medium / 2

        MaterialIcon {
            anchors.centerIn: parent
            animate: true
            fill: 0
            text: Colours.light ? "light_mode" : "dark_mode"
            color: Colours.palette.m3inverseOnSurface
            fontStyle.pointSize: Tokens.font.icon.medium.pointSize
        }

        StateLayer {
            id: themeState

            anchors.fill: parent
            radius: parent.radius
            onClicked: Colours.setMode(Colours.light ? "dark" : "light")
        }

        Tooltip {
            parent: root.Window.contentItem
            target: themeButton
            text: Colours.light ? qsTr("Switch to dark theme") : qsTr("Switch to light theme")
        }
    }

    StyledRect {
        id: nightButton

        property bool hovered: nightState.containsMouse

        Layout.fillWidth: true
        implicitHeight: Tokens.sizes.osd.sliderWidth
        color: Colours.palette.m3inverseSurface
        topLeftRadius: Tokens.rounding.medium / 2
        topRightRadius: Tokens.rounding.medium / 2
        bottomLeftRadius: Tokens.rounding.full
        bottomRightRadius: Tokens.rounding.full

        MaterialIcon {
            anchors.centerIn: parent
            animate: true
            fill: 0
            text: "moon_stars"
            color: HyprSunset.active ? Colours.palette.m3primary : Colours.palette.m3inverseOnSurface
            fontStyle.pointSize: Tokens.font.icon.medium.pointSize
        }

        StateLayer {
            id: nightState

            anchors.fill: parent
            radius: parent.radius
            onClicked: {
                if (HyprSunset.available) {
                    HyprSunset.toggleNightLight();
                    return;
                }
                Notifs.addShellNotification({
                    appName: "Caelestia",
                    summary: qsTr("Night mode unavailable"),
                    body: qsTr("Night Color is not available on this system."),
                    materialIcon: "error",
                    resident: false
                });
            }
        }

        Tooltip {
            parent: root.Window.contentItem
            target: nightButton
            text: HyprSunset.active ? qsTr("Disable night mode") : qsTr("Enable night mode")
        }
    }
}
