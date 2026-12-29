pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.components.effects
import qs.components.images
import qs.components.widgets
import qs.services
import qs.utils

Item {
    id: root

    required property var bar

    property real spacing: Tokens.spacing.medium

    property real padding: Tokens.padding.medium

    readonly property real configuredItemSize: Math.max(16, Math.min(bar.thickness, Config.bar.dock.iconSize))
    readonly property real iconSize: Math.floor(configuredItemSize * 0.85 / 2) * 2
    readonly property bool launcherShown: Config.bar.dock.showLauncher
    readonly property int launcherSlots: launcherShown ? 1 : 0
    readonly property bool contextMenuOpen: Boolean(bar.popouts && bar.popouts.isDockMenu)
    readonly property string screenName: (root.bar && root.bar.screen) ? root.bar.screen.name : ""
    readonly property bool startupComplete: dockList.startupComplete

    function handleWheel(angleDelta: point): void {
        dockList.scrollByWheel(angleDelta, Qt.point(0, 0));
    }

    function handleHover(relPos: real, isHorizontal: bool): void {
        if (root.contextMenuOpen) return;

        const itemSize = container.itemSize;
        const adjustedPos = isHorizontal ? relPos - container.x - padding : relPos - container.y - padding;
        const visibleSpan = isHorizontal ? dockList.width : dockList.height;

        if (adjustedPos < -itemSize || adjustedPos > visibleSpan + itemSize) {
            bar.popouts.close();
            return;
        }

        // Which item is hovered comes from the item itself; working an index out here
        // needed the header slot and drifted, closing the preview of the icons at the ends.
    }

    implicitWidth: bar.isHorizontal ? container.width : container.implicitWidth
    implicitHeight: bar.isHorizontal ? container.implicitHeight : container.height

    onVisibleChanged: dockList.schedulePublishMinimizeGeometry()
    onXChanged: dockList.schedulePublishMinimizeGeometry()
    onYChanged: dockList.schedulePublishMinimizeGeometry()

    Component.onCompleted: {
        if (root.bar && root.bar.screen)
            Visibilities.registerDock(root.bar.screen, root);
    }

    Component.onDestruction: {
        if (root.bar && root.bar.screen)
            Visibilities.unregisterDock(root.bar.screen);
    }

    Item {
        id: hoverArea

        readonly property real crossMargin: bar.isHorizontal
            ? Math.max(0, (bar.height - container.height) / 2)
            : Math.max(0, (bar.width - container.width) / 2)

        z: 1000
        x: bar.isHorizontal ? container.x : -crossMargin
        y: bar.isHorizontal ? -crossMargin : container.y
        width: bar.isHorizontal ? container.width : Math.max(container.width, bar.width)
        height: bar.isHorizontal ? Math.max(container.height, bar.height) : container.height

        HoverHandler {
            id: dockHover

            enabled: !root.contextMenuOpen
        }
    }

    StyledRect {
        id: container

        property int __itemCount: DockManager.dock(root.screenName, "bar").count + root.launcherSlots
        property real itemSize: root.configuredItemSize
        property real __computedContentWidth: dockList ? dockList.contentSpan : 0

        property string currentZone: {
            const zone = bar.zones.find(z => z.entries.some(e => e.id === "dock"));
            return zone ? zone.zone : "middle";
        }

        property real availableSize: {
            if (!bar) return 9999;

            const W = bar.isHorizontal ? bar.width : bar.height;
            const spacing = Tokens.spacing.medium;
            const pad = bar.vPadding;

            let otherSize = 0;
            if (root.parent && root.parent.parent) {
                const layout = root.parent.parent;
                for (let i = 0; i < layout.children.length; i++) {
                    const child = layout.children[i];
                    if (child !== root.parent && child.visible) {
                        otherSize += (bar.isHorizontal ? child.implicitWidth : child.implicitHeight) + spacing;
                    }
                }
            }

            let result = 0;
            if (currentZone === "left") {
                const M = bar.middleZoneSize;
                const R = bar.rightZoneSize;
                let maxZone = W - 2*pad;
                if (M > 0) maxZone = W / 2 - M / 2 - spacing - pad;
                else if (R > 0) maxZone = W - R - spacing - 2*pad;

                result = Math.max(0, maxZone - otherSize);
            } else if (currentZone === "right") {
                const L = bar.leftZoneSize;
                const M = bar.middleZoneSize;
                let maxZone = W - 2*pad;
                if (M > 0) maxZone = W / 2 - M / 2 - spacing - pad;
                else if (L > 0) maxZone = W - L - spacing - 2*pad;

                result = Math.max(0, maxZone - otherSize);
            } else {
                const L = bar.leftZoneSize;
                const R = bar.rightZoneSize;
                let maxZone = W - 2*pad;
                if (L > 0) maxZone -= (L + spacing);
                if (R > 0) maxZone -= (R + spacing);

                result = Math.max(0, maxZone - otherSize);
            }

            return result;
        }

        property int maxHorizontalItems: Math.max(0, Math.floor((availableSize - padding * 2 - itemSize * 0.5) / (itemSize + spacing)))
        property real maxHorizontalSize: maxHorizontalItems >= 1 ? ((maxHorizontalItems + 0.5) * itemSize + maxHorizontalItems * spacing + padding * 2) : availableSize
        property int maxVerticalItems: Math.max(0, Math.floor((availableSize - padding * 2 - itemSize * 0.5) / (itemSize + spacing)))
        property real maxVerticalSize: maxVerticalItems >= 1 ? ((maxVerticalItems + 0.5) * itemSize + maxVerticalItems * spacing + padding * 2) : availableSize

        color: Qt.alpha(Colours.tPalette.m3surfaceContainer, Config.bar.dock.background && __itemCount > 0 ? Config.bar.widgetBackgroundOpacity : 0)
        radius: Config.bar.roundedWidgets ? Tokens.rounding.small : Tokens.rounding.full
        implicitWidth: bar.isHorizontal ? (__computedContentWidth + padding * 2) : bar.thickness
        implicitHeight: bar.isHorizontal ? bar.thickness : (__computedContentWidth + padding * 2)
        width: bar.isHorizontal ? Math.min(implicitWidth, Config.bar.dock.labelMode !== "none" ? availableSize : maxHorizontalSize) : implicitWidth
        height: !bar.isHorizontal ? Math.min(implicitHeight, maxVerticalSize) : implicitHeight

        onXChanged: dockList.schedulePublishMinimizeGeometry()
        onYChanged: dockList.schedulePublishMinimizeGeometry()
        onItemSizeChanged: dockList.schedulePublishMinimizeGeometry()

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: container.__itemCount > 0

            onClicked: mouse => {
                const popouts = root.bar?.popouts;
                if (!popouts)
                    return;
                popouts.sourcePanel = "bar";
                popouts.open("dockbgcontext", container);
                mouse.accepted = true;
            }
        }

        Item {
            id: layout

            anchors.fill: parent

            WheelHandler {
                id: wheelHandler

                target: null
                orientation: Qt.Vertical | Qt.Horizontal

                onWheel: event => {
                    dockList.scrollByWheel(event.angleDelta, event.pixelDelta);
                }
            }

            Item {
                id: listClip

                readonly property real crossMargin: Math.ceil(container.itemSize * Math.max(1, Config.bar.dock.maxMagnification))

                x: bar.isHorizontal ? root.padding : (Config.bar.position === "left" ? 0 : container.width - width)
                y: bar.isHorizontal ? (Config.bar.position === "top" ? 0 : container.height - height) : root.padding
                width: bar.isHorizontal ? (container.width - root.padding * 2) : (container.width + crossMargin)
                height: bar.isHorizontal ? (container.height + crossMargin) : (container.height - root.padding * 2)
                clip: dockList.interactive

                DockListView {
                    id: dockList

                    x: bar.isHorizontal ? 0 : (Config.bar.position === "left" ? Math.round((container.width - container.itemSize) / 2) : listClip.width - container.width + Math.round((container.width - container.itemSize) / 2))
                    y: bar.isHorizontal ? (Config.bar.position === "top" ? Math.round((container.height - container.itemSize) / 2) : listClip.height - container.height + Math.round((container.height - container.itemSize) / 2)) : 0
                    width: bar.isHorizontal ? listClip.width : container.itemSize
                    height: bar.isHorizontal ? container.itemSize : listClip.height

                    screenName: root.screenName
                    source: "bar"
                    configNode: Config.bar.dock
                    itemSize: container.itemSize
                    iconSize: root.iconSize
                    spacing: root.spacing
                    position: Config.bar.position
                    launcherVisible: root.launcherShown
                    launcherInGrid: true
                    launcherComponent: launcherTile
                    popouts: bar.popouts
                    pointerArea: hoverArea
                    pointerActive: dockHover.hovered && !root.contextMenuOpen
                    scrollActive: dockHover.hovered
                    pointerPosition: dockHover.hovered ? Qt.point(dockHover.point.position.x, dockHover.point.position.y) : Qt.point(0, 0)
                    publishEnabled: root.visible
                    scrollBarMargin: -root.padding + 2
                }
            }
        }

        Component {
            id: launcherTile

            Item {
                id: launcherItem

                readonly property bool hovered: {
                    if (!dockHover.hovered)
                        return false;
                    const p = hoverArea.mapToItem(container, dockHover.point.position.x, dockHover.point.position.y);
                    const crossPos = root.bar.isHorizontal ? p.y : p.x;
                    const crossMax = root.bar.isHorizontal ? container.height : container.width;
                    if (crossPos < 0 || crossPos > crossMax)
                        return false;
                    const cursorPos = root.bar.isHorizontal ? p.x : p.y;
                    const origin = launcherItem.mapToItem(container, 0, 0);
                    const itemStart = root.bar.isHorizontal ? origin.x : origin.y;
                    return cursorPos >= itemStart && cursorPos < itemStart + container.itemSize;
                }

                implicitWidth: container.itemSize
                implicitHeight: container.itemSize
                width: container.itemSize
                height: container.itemSize
                visible: root.launcherShown

                StyledRect {
                    width: container.itemSize
                    height: container.itemSize
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3onSurface
                    // An open launcher should not keep its own tile highlighted.
                    opacity: launcherItem.hovered && !Visibilities.launcher ? 0.12 : 0

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                OsIcon {
                    x: root.bar.isHorizontal ? Math.round((container.itemSize - width) / 2) : Math.round((parent.width - width) / 2)
                    y: root.bar.isHorizontal ? Math.round((parent.height - height) / 2) : Math.round((container.itemSize - height) / 2)
                    bar: root.bar
                    iconSize: root.iconSize
                    interactive: false
                }

                MouseArea {
                    width: container.itemSize
                    height: container.itemSize
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor

                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            const popouts = root.bar.popouts;
                            if (!popouts)
                                return;
                            popouts.sourcePanel = "bar";
                            popouts.toggle("osiconcontext", launcherItem);
                            return;
                        }
                        Visibilities.toggleLauncher("");
                    }
                }

                // The launcher is not an app, so it has nothing to preview: hovering it
                // drops whatever preview the previous icon left open.
                Item {
                    width: container.itemSize
                    height: container.itemSize

                    HoverHandler {
                        enabled: !root.contextMenuOpen
                        onHoveredChanged: {
                            if (hovered && bar.popouts.is("dockhover"))
                                bar.popouts.close();
                        }
                    }
                }
            }
        }
    }
}
