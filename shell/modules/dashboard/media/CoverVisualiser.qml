pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import M3Shapes
import Caelestia.Config
import qs.components
import qs.components.widgets
import qs.services

Item {
    id: root

    readonly property real spacing: Tokens.spacing.medium
    readonly property real maxMagnitude: (implicitWidth - cover.implicitWidth) / 2 - spacing
    property bool live: true

    CircularVisualiser {
        anchors.fill: parent
        visible: root.visible && root.live
        active: root.visible && root.live
        shape: cover.shape
        spacing: root.spacing
        maxMagnitude: root.maxMagnitude
    }

    CoverArt {
        id: cover

        live: root.live
        anchors.centerIn: parent
        shape.shape: MaterialShape.Cookie9Sided
        implicitWidth: Tokens.sizes.dashboard.mediaCoverArtSize
        implicitHeight: Tokens.sizes.dashboard.mediaCoverArtSize
    }
}
