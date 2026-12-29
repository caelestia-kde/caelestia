pragma ComponentBehavior: Bound

import QtQuick

MouseArea {
    id: root

    required property var popouts
    required property Item target
    required property string popoutName
    property string contextName: ""

    anchors.fill: parent
    acceptedButtons: contextName ? (Qt.LeftButton | Qt.RightButton) : Qt.LeftButton
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => {
        if (!root.popouts)
            return;
        if (mouse.button === Qt.RightButton)
            root.popouts.open(root.contextName || root.popoutName, root.target, "bar");
        else
            root.popouts.toggle(root.popoutName, root.target, "bar", true);
        mouse.accepted = true;
    }
}
