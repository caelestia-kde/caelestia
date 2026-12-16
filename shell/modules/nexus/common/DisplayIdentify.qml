pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    Variants {
        model: Screens.screens

        PanelWindow {
            id: window

            required property ShellScreen modelData

            readonly property var output: Displays.connected.find(item => item.name === window.modelData.name) ?? null
            readonly property bool shown: window.output !== null && window.output.enabled

            visible: window.shown
            screen: window.modelData
            color: "transparent"
            WlrLayershell.namespace: "display-identify"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            mask: Region {
                width: 0
                height: 0
            }
            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }

            StyledRect {
                anchors.centerIn: parent
                implicitWidth: card.implicitWidth + Tokens.padding.large * 2
                implicitHeight: card.implicitHeight + Tokens.padding.large * 2
                radius: Tokens.rounding.extraLarge
                color: Colours.palette.m3primaryContainer
                border.width: 2
                border.color: Colours.palette.m3primary

                ColumnLayout {
                    id: card

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: window.output ? Displays.displayIndex(window.output) : ""
                        color: Colours.palette.m3onPrimaryContainer
                        font.pointSize: Math.round(Tokens.font.headline.medium.pointSize * 2.4)
                        font.weight: Font.Bold
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: window.width - Tokens.padding.large * 4
                        visible: text.length > 0
                        text: window.output ? Displays.displayName(window.output) : ""
                        color: Colours.palette.m3onPrimaryContainer
                        font: Tokens.font.title.large
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
