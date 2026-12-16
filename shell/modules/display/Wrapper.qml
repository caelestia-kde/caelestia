pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property ShellScreen screen
    required property DrawerVisibilities visibilities

    readonly property bool shouldBeActive: visibilities.display && Displays.connected.length > 0 && !visibilities.overview
    /// Fits the center-aligned hero carousel (one large item and a small item
    /// on each side) with the Material padding and item spacing.
    readonly property real panelWidth: Math.min(400, screen.width - Tokens.padding.large * 2)
    property real offsetScale: shouldBeActive ? 0 : 1

    visible: offsetScale < 1
    width: panelWidth
    height: content.item?.implicitHeight ?? 0
    implicitWidth: panelWidth
    implicitHeight: height
    x: (parent.width - width) / 2
    y: parent.height - height + offsetScale * (height + Tokens.spacing.extraLarge)
    opacity: 1 - offsetScale

    onShouldBeActiveChanged: {
        if (!shouldBeActive && visibilities.display && Displays.connected.length === 0)
            visibilities.display = false;
    }

    Behavior on offsetScale {
        Anim {}
    }

    Loader {
        id: content

        width: root.width
        active: root.shouldBeActive || root.visible
        sourceComponent: Content {
            visibilities: root.visibilities
        }
    }
}
