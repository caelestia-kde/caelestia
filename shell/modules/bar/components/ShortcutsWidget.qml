pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.bar

Item {
    id: root

    required property var popouts

    readonly property bool isHorizontal: Config.bar.position === "top" || Config.bar.position === "bottom"
    readonly property int barThickness: BarWidgets.barThickness

    implicitWidth: root.barThickness
    implicitHeight: root.barThickness

    visible: enabled

    MaterialIcon {
        id: icon

        anchors.centerIn: parent
        text: "toggle_on"
        color: (root.popouts.is("shortcuts") || root.popouts.is("elementscontext"))
            ? Colours.palette.m3onSecondaryContainer
            : Colours.palette.m3primary
        fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()
    }

    MouseArea {
        id: clickArea

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.popouts.toggle("shortcuts", root, "bar", true);
            else if (mouse.button === Qt.RightButton)
                root.popouts.toggle("elementscontext", root, "bar", true);
            mouse.accepted = true;
        }
    }
}