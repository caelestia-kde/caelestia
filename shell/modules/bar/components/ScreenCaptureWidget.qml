pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.modules.bar
import qs.modules.bar.popouts as BarPopouts

StyledRect {
    id: root

    required property var popouts

    readonly property bool isHorizontal: Config.bar.position === "top" || Config.bar.position === "bottom"
    readonly property int barThickness: BarWidgets.barThickness

    implicitWidth: root.barThickness
    implicitHeight: root.barThickness

    color: (root.popouts.is("screencapture") || root.popouts.is("screencapturecontext"))
        ? Colours.palette.m3secondaryContainer
        : (clickArea.containsMouse ? Colours.tPalette.m3surfaceContainerHigh : "transparent")
    radius: Config.bar.roundedWidgets ? Tokens.rounding.small : Tokens.rounding.full

    visible: enabled

    Behavior on color {
        CAnim {}
    }

    MaterialIcon {
        anchors.centerIn: parent
        text: Recorder.running ? "screen_record" : "photo_camera"
        color: (root.popouts.is("screencapture") || root.popouts.is("screencapturecontext"))
            ? Colours.palette.m3onSecondaryContainer
            : Colours.palette.m3primary
        fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()

        Behavior on color {
            CAnim {}
        }
    }

    MouseArea {
        id: clickArea

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.popouts.toggle("screencapture", root, "bar", true);
            else if (mouse.button === Qt.RightButton)
                root.popouts.toggle("screencapturecontext", root, "bar", true);
            mouse.accepted = true;
        }
    }
}
