pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQml
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

StyledRect {
    id: root

    readonly property alias popupOpen: selectorMenu.expanded

    property bool hovered: buttonState.containsMouse

    function outputIcon(node: PwNode): string {
        if (!node)
            return "speaker";
        const props = node.properties ?? {};
        const iconName = ((props["device.icon_name"] || props["device.icon-name"] || "") + "").toLowerCase();
        const bus = ((props["device.bus"] || "") + "").toLowerCase();
        const text = ((props["node.nick"] || node.description || node.name || "") + " " + (node.name || "") + " " + iconName).toLowerCase();
        if (iconName.includes("headset") || text.includes("headset"))
            return "headset";
        if (iconName.includes("headphone") || text.includes("earbud") || text.includes("buds") || text.includes("airpods"))
            return "earbuds";
        if (text.includes("headphone") || text.includes("over-ear") || text.includes("studio"))
            return "headphones";
        if (text.includes("hdmi") || text.includes("displayport") || text.includes(" tv"))
            return "tv";
        if (text.includes("bluetooth"))
            return "bluetooth_audio";
        if (bus === "usb" && !text.includes("speaker"))
            return "headset";
        return "speaker";
    }

    function outputName(node: PwNode): string {
        return node?.properties?.["node.nick"] || node?.description || node?.name || qsTr("Unknown device");
    }

    function refreshMenu(): void {
        const entries = [];
        for (let i = 0; i < sinkItems.count; i++) {
            const entry = sinkItems.objectAt(i);
            if (entry)
                entries.push(entry);
        }
        selectorMenu.dynamicModel = entries;
    }

    implicitWidth: Tokens.sizes.osd.sliderWidth
    implicitHeight: Tokens.sizes.osd.sliderWidth
    color: Colours.palette.m3inverseSurface
    topLeftRadius: Tokens.rounding.medium / 2
    topRightRadius: Tokens.rounding.medium / 2
    bottomLeftRadius: Tokens.rounding.full
    bottomRightRadius: Tokens.rounding.full

    Component.onCompleted: refreshMenu()

    MaterialIcon {
        anchors.centerIn: parent
        animate: true
        text: root.outputIcon(Audio.sink)
        color: Colours.palette.m3inverseOnSurface
        fontStyle.pointSize: Tokens.font.icon.medium.pointSize
    }

    StateLayer {
        id: buttonState

        anchors.fill: parent
        radius: parent.radius
        onClicked: {
            root.refreshMenu();
            if (sinkItems.count > 0)
                selectorMenu.expanded ? selectorMenu.close() : selectorMenu.expanded = true;
        }
    }

    Tooltip {
        parent: root.Window.contentItem
        target: root
        text: qsTr("Output device")
    }

    Instantiator {
        id: sinkItems

        model: Audio.sinks

        onObjectAdded: root.refreshMenu()
        onObjectRemoved: root.refreshMenu()

        delegate: MenuItem {
            required property PwNode modelData

            text: root.outputName(modelData)
            icon: root.outputIcon(modelData)
            trailingIcon: Audio.sink?.id === modelData.id ? "check" : ""
            value: modelData
        }
    }

    Menu {
        id: selectorMenu

        attachTo: root
        dynamicModel: []

        onExpandedChanged: hover.entered = false

        onItemSelected: item => {
            if (item?.value)
                Audio.setAudioSink(item.value);
            selectorMenu.close();
        }

        HoverHandler {
            id: hover

            property bool entered: false

            onPointChanged: {
                if (!selectorMenu.expanded)
                    return;
                const bg = selectorMenu.backgroundItem;
                const p = point.position;
                const inMenu = p.x >= bg.x && p.x <= bg.x + bg.width && p.y >= bg.y && p.y <= bg.y + bg.height;
                if (inMenu)
                    entered = true;
                else if (entered)
                    selectorMenu.close();
            }
        }
    }
}
