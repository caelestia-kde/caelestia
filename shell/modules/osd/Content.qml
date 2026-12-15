pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property Brightness.Monitor monitor
    required property DrawerVisibilities visibilities

    required property real volume
    required property bool muted
    required property real sourceVolume
    required property bool sourceMuted
    required property real brightness

    readonly property bool micActive: Config.osd.enableMicrophone && (!Config.osd.enableBrightness || !root.visibilities.session)
    readonly property bool brightnessActive: Config.osd.enableBrightness
    readonly property bool popupOpen: outputSelector.popupOpen || micPopup.popupOpen

    function getVolumeIcon(value: real, muted: bool): string {
        return OsdFunctions.getVolumeIcon(value, muted);
    }

    function getMicIcon(value: real, muted: bool): string {
        return OsdFunctions.getMicIcon(value, muted);
    }

    function getBrightnessIcon(value: real): string {
        return OsdFunctions.getBrightnessIcon(value);
    }

    function getIcon(type: string, value: real, muted: bool): string {
        return OsdFunctions.getIcon(type, value, muted);
    }

    function getTitle(type: string): string {
        return OsdFunctions.getTitle(type);
    }

    function isEnabled(type: string): bool {
        return OsdFunctions.isEnabled(type);
    }

    implicitWidth: layout.implicitWidth + Tokens.padding.large * 2
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    ColumnLayout {
        id: layout

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Math.floor(Tokens.spacing.extraSmall / 2)

            StyledRect {
                id: volumeCapsule

                Layout.alignment: Qt.AlignHCenter
                implicitWidth: Tokens.sizes.osd.sliderWidth
                implicitHeight: Config.osd.enableVolume !== false ? Tokens.sizes.osd.sliderHeight : 0
                visible: Config.osd.enableVolume !== false
                color: Colours.layer(Colours.palette.m3surfaceContainer, 2)
                topLeftRadius: Tokens.rounding.full
                topRightRadius: Tokens.rounding.full
                bottomLeftRadius: Tokens.rounding.medium / 2
                bottomRightRadius: Tokens.rounding.medium / 2

                CustomMouseArea {
                    function onWheel(event: WheelEvent) {
                        if (event.angleDelta.y > 0)
                            Audio.incrementVolume();
                        else if (event.angleDelta.y < 0)
                            Audio.decrementVolume();
                    }

                    anchors.fill: parent

                    FilledSlider {
                        anchors.fill: parent

                        trackColour: "transparent"
                        bottomRadius: Tokens.rounding.medium / 2
                        icon: root.getVolumeIcon(value, root.muted)
                        value: root.volume
                        to: GlobalConfig.services.maxVolume
                        animationMode: Config.osd.sliderAnimation
                        onMoved: Audio.setVolume(value)
                    }
                }
            }

            OutputSelector {
                id: outputSelector

                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Tokens.sizes.osd.sliderWidth
                Layout.preferredHeight: Tokens.sizes.osd.sliderWidth
            }
        }

        MicControls {
            id: micPopup

            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Tokens.sizes.osd.sliderWidth
            Layout.preferredHeight: root.micActive ? implicitHeight : 0
            visible: root.micActive
        }

        BrightnessControls {
            id: brightnessControls

            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Tokens.sizes.osd.sliderWidth
            Layout.preferredHeight: root.brightnessActive ? implicitHeight : 0
            visible: root.brightnessActive
            monitor: root.monitor
        }
    }
}
