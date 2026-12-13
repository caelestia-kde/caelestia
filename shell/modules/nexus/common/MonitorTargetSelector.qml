pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    property string targetScreen: ""
    property var configNode: null

    readonly property bool hasOverrides: Boolean(root.targetScreen.length > 0 && root.configNode && root.configNode.overrides && root.configNode.overrides.length > 0)

    function resetAllOverrides(): void {
        if (!root.hasOverrides)
            return;
        const keys = [...root.configNode.overrides];
        for (let i = 0; i < keys.length; i++)
            root.configNode.resetOption(keys[i]);
    }

    Layout.fillWidth: true
    visible: Screens.screens.length > 1 || root.targetScreen.length > 0
    implicitHeight: 48
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    Row {
        id: layout

        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.small

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            text: "monitor"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Target screen")
            font: Tokens.font.label.medium
            color: Colours.palette.m3onSurfaceVariant
        }

        StyledRect {
            anchors.verticalCenter: parent.verticalCenter
            width: globalLabel.implicitWidth + Tokens.padding.medium * 2
            height: 28
            radius: Tokens.rounding.full
            color: root.targetScreen === "" ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHigh

            StateLayer {
                radius: parent.radius
                onClicked: root.targetScreen = ""
            }

            StyledText {
                id: globalLabel

                anchors.centerIn: parent
                text: qsTr("Global")
                font: Tokens.font.label.medium
                color: root.targetScreen === "" ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
            }
        }

        Repeater {
            model: Screens.screens

            delegate: StyledRect {
                id: screenChip

                required property ShellScreen modelData
                readonly property bool selected: root.targetScreen === modelData.name

                anchors.verticalCenter: parent.verticalCenter
                width: screenLabel.implicitWidth + Tokens.padding.medium * 2
                height: 28
                radius: Tokens.rounding.full
                color: screenChip.selected ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHigh

                StateLayer {
                    radius: parent.radius
                    onClicked: root.targetScreen = screenChip.modelData.name
                }

                StyledText {
                    id: screenLabel

                    anchors.centerIn: parent
                    text: screenChip.modelData.name
                    font: Tokens.font.label.medium
                    color: screenChip.selected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                }
            }
        }

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.hasOverrides
            icon: "restore"
            type: IconButton.Text
            Accessible.name: qsTr("Reset monitor overrides")
            onClicked: root.resetAllOverrides()
        }
    }
}
