pragma ComponentBehavior: Bound

import QtQuick
import QtQml
import Quickshell
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root

    readonly property alias popupOpen: sourceMenu.expanded

    implicitWidth: Tokens.sizes.osd.sliderWidth
    spacing: Math.floor(Tokens.spacing.extraSmall / 2)

    function sourceIcon(node: PwNode): string {
        if (!node)
            return "settings_voice";
        const props = node.properties ?? {};
        const text = ((props["node.nick"] || node.description || node.name || "") + " " + (node.name || "") + " " + (props["device.icon_name"] || props["device.icon-name"] || "")).toLowerCase();
        if (text.includes("headset"))
            return "headset_mic";
        if (text.includes("bluetooth") || text.includes("airpods") || text.includes("buds"))
            return "bluetooth_audio";
        return "settings_voice";
    }

    function sourceName(node: PwNode): string {
        return node?.properties?.["node.nick"] || node?.description || node?.name || qsTr("Unknown device");
    }

    function refreshMenu(): void {
        const entries = [];
        for (let i = 0; i < sourceItems.count; i++) {
            const entry = sourceItems.objectAt(i);
            if (entry)
                entries.push(entry);
        }
        sourceMenu.dynamicModel = entries;
    }

    Component.onCompleted: refreshMenu()

    StyledRect {
        id: micSliderCapsule

        Layout.fillWidth: true
        implicitHeight: Tokens.sizes.osd.sliderHeight
        color: Colours.layer(Colours.palette.m3surfaceContainer, 2)
        topLeftRadius: Tokens.rounding.full
        topRightRadius: Tokens.rounding.full
        bottomLeftRadius: Tokens.rounding.medium / 2
        bottomRightRadius: Tokens.rounding.medium / 2

        CustomMouseArea {
            anchors.fill: parent

            function onWheel(event: WheelEvent) {
                if (event.angleDelta.y > 0)
                    Audio.incrementSourceVolume();
                else if (event.angleDelta.y < 0)
                    Audio.decrementSourceVolume();
            }

            FilledSlider {
                anchors.fill: parent

                trackColour: "transparent"
                bottomRadius: Tokens.rounding.medium / 2
                icon: Audio.sourceMuted ? "mic_off" : "mic"
                value: Audio.sourceVolume
                to: GlobalConfig.services.maxVolume
                animationMode: Config.osd.sliderAnimation
                onMoved: Audio.setSourceVolume(value)
            }
        }
    }

    StyledRect {
        id: sourceButton

        property bool hovered: sourceState.containsMouse

        Layout.fillWidth: true
        implicitHeight: Tokens.sizes.osd.sliderWidth
        color: Colours.palette.m3inverseSurface
        topLeftRadius: Tokens.rounding.medium / 2
        topRightRadius: Tokens.rounding.medium / 2
        bottomLeftRadius: Tokens.rounding.full
        bottomRightRadius: Tokens.rounding.full

        MaterialIcon {
            anchors.centerIn: parent
            text: "expand_more"
            color: Colours.palette.m3inverseOnSurface
            fontStyle.pointSize: Tokens.font.icon.medium.pointSize
            rotation: sourceMenu.expanded ? 180 : 0

            Behavior on rotation {
                Anim {
                    type: Anim.StandardSmall
                }
            }
        }

        StateLayer {
            id: sourceState

            anchors.fill: parent
            radius: parent.radius
            onClicked: {
                root.refreshMenu();
                if (sourceItems.count > 0)
                    sourceMenu.expanded ? sourceMenu.close() : sourceMenu.expanded = true;
            }
        }

        Tooltip {
            parent: root.Window.contentItem
            target: sourceButton
            text: qsTr("Microphone source")
        }
    }

    Instantiator {
        id: sourceItems

        model: Audio.sources

        onObjectAdded: root.refreshMenu()
        onObjectRemoved: root.refreshMenu()

        delegate: MenuItem {
            required property PwNode modelData

            text: root.sourceName(modelData)
            icon: root.sourceIcon(modelData)
            trailingIcon: Audio.source?.id === modelData.id ? "check" : ""
            value: modelData
        }
    }

    Menu {
        id: sourceMenu

        attachTo: sourceButton
        dynamicModel: []

        HoverHandler {
            id: hover

            property bool entered: false

            onPointChanged: {
                if (!sourceMenu.expanded)
                    return;
                const bg = sourceMenu.backgroundItem;
                const p = point.position;
                const inMenu = p.x >= bg.x && p.x <= bg.x + bg.width && p.y >= bg.y && p.y <= bg.y + bg.height;
                if (inMenu)
                    entered = true;
                else if (entered)
                    sourceMenu.close();
            }
        }

        onExpandedChanged: hover.entered = false

        onItemSelected: item => {
            if (item?.value)
                Audio.setAudioSource(item.value);
            sourceMenu.close();
        }
    }



}
