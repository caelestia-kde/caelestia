pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import qs.components.widgets
import qs.services

Item {
    id: root

    property MprisPlayer player: Players.active
    property bool live: true

    readonly property string artUrl: Players.getArtUrl(root.player)
    readonly property bool isPlaying: root.player?.isPlaying ?? false

    VinylDisc {
        anchors.centerIn: parent
        width: Math.min(root.width, root.height)
        height: width
        visible: root.live
        isPlaying: root.live && root.isPlaying
        artUrl: root.artUrl
    }
}
