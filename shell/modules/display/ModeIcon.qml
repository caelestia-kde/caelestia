import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    property string icon: ""
    property string value: ""
    property string label: ""
    property real iconScale: 1
    property bool selected: false
    property color colour: Colours.palette.m3onSurfaceVariant
    readonly property bool extend: root.value === "extend"
    readonly property real pairScale: root.iconScale * (root.selected ? 0.85 : 0.5)

    implicitWidth: root.extend ? pair.implicitWidth : glyph.implicitWidth
    implicitHeight: root.extend ? pair.implicitHeight : glyph.implicitHeight
    width: implicitWidth
    height: implicitHeight

    MaterialIcon {
        id: glyph

        visible: !root.extend
        anchors.centerIn: parent
        text: root.icon
        fontStyle: Tokens.font.icon.builders.extraLarge.scale(root.iconScale).build()
        color: root.colour
    }

    StyledText {
        visible: !root.extend && root.label.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(root.height * 0.08)
        text: root.label
        color: root.colour
        font.pixelSize: Math.round(root.height * (root.label.length > 1 ? 0.28 : 0.4))
        font.weight: Font.DemiBold
    }

    Row {
        id: pair

        visible: root.extend
        anchors.centerIn: parent
        spacing: Math.round(Tokens.spacing.extraSmall * root.pairScale)

        MaterialIcon {
            text: "monitor"
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(root.pairScale).build()
            color: root.colour
        }

        MaterialIcon {
            text: "monitor"
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(root.pairScale).build()
            color: root.colour
        }
    }
}
