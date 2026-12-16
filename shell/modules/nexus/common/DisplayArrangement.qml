pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

Item {
    id: root

    property var outputs: Displays.enabled
    property string selectedOutput: ""
    property real previewHeight: 360
    property Component footer: null
    property bool footerActive: false

    property string draggedName: ""
    property real draggedX: 0
    property real draggedY: 0
    property real dragTargetX: 0
    property real dragTargetY: 0
    property bool dragAnimationEnabled: false
    property bool pressActive: false
    property bool dragMoved: false
    property real pressX: 0
    property real pressY: 0
    property real dragOriginalX: 0
    property real dragOriginalY: 0
    property real dragScale: 0.0001

    property string hoveredName: ""

    readonly property bool interactive: (root.outputs ?? []).length > 1
    readonly property bool hasFooter: root.footerActive && footerLoader.item !== null
    readonly property real footerHeight: root.hasFooter ? footerLoader.item.implicitHeight + Tokens.padding.small * 2 : 0
    readonly property real actionHeight: actionRow.visible ? actionRow.implicitHeight + Tokens.spacing.small : 0
    readonly property var boxes: {
        const items = root.layoutItems(root.draggedName, root.draggedX, root.draggedY);
        return root.previewBoxes(items, root.mappingFor(items));
    }

    signal displaySelected(string name)
    signal displayMoved(string name, int x, int y)
    signal identifyRequested
    signal detectRequested

    /// The canvas is deliberately larger than the tight desktop bounds. Half
    /// of the largest display is left on every side for dragging, so a
    /// stretched-out layout still has somewhere to go.
    function layoutItems(overrideName: string, overrideX: real, overrideY: real): var {
        const items = [];
        for (let i = 0; i < (root.outputs ?? []).length; i++) {
            const output = root.outputs[i];
            const geometry = Displays.outputGeometry(output);
            if (geometry.width <= 0 || geometry.height <= 0)
                continue;
            const isDragged = String(output.name) === overrideName;
            items.push({
                output: output,
                name: String(output.name),
                number: Displays.displayIndex(output),
                label: Displays.displayName(output),
                layoutX: isDragged ? overrideX : geometry.x,
                layoutY: isDragged ? overrideY : geometry.y,
                layoutWidth: geometry.width,
                layoutHeight: geometry.height
            });
        }
        return items;
    }

    function mappingFor(items: var): var {
        if (!items || items.length === 0)
            return { scale: 0.0001, offsetX: 0, offsetY: 0 };

        let minX = Infinity;
        let minY = Infinity;
        let maxX = -Infinity;
        let maxY = -Infinity;
        let largestWidth = 0;
        let largestHeight = 0;

        for (const item of items) {
            minX = Math.min(minX, item.layoutX);
            minY = Math.min(minY, item.layoutY);
            maxX = Math.max(maxX, item.layoutX + item.layoutWidth);
            maxY = Math.max(maxY, item.layoutY + item.layoutHeight);
            largestWidth = Math.max(largestWidth, item.layoutWidth);
            largestHeight = Math.max(largestHeight, item.layoutHeight);
        }

        if ((root.outputs ?? []).length > 1) {
            minX -= largestWidth / 2;
            maxX += largestWidth / 2;
            minY -= largestHeight / 2;
            maxY += largestHeight / 2;
        }

        const layoutWidth = Math.max(1, maxX - minX);
        const layoutHeight = Math.max(1, maxY - minY);
        const padding = Tokens.padding.large;
        const availableWidth = Math.max(1, root.width - padding * 2);
        const availableHeight = Math.max(1, root.height - padding * 2 - root.actionHeight - root.footerHeight);
        const scale = Math.max(0.0001, Math.min(availableWidth / layoutWidth, availableHeight / layoutHeight));
        const originX = padding + (availableWidth - layoutWidth * scale) / 2;
        const originY = padding + root.actionHeight + (availableHeight - layoutHeight * scale) / 2;
        return {
            scale: scale,
            offsetX: originX - minX * scale,
            offsetY: originY - minY * scale
        };
    }

    function previewBoxes(items: var, mapping: var): var {
        const result = [];
        for (const item of items) {
            result.push({
                output: item.output,
                name: item.name,
                number: item.number,
                label: item.label,
                layoutX: item.layoutX,
                layoutY: item.layoutY,
                layoutWidth: item.layoutWidth,
                layoutHeight: item.layoutHeight,
                x: item.layoutX * mapping.scale + mapping.offsetX,
                y: item.layoutY * mapping.scale + mapping.offsetY,
                width: item.layoutWidth * mapping.scale,
                height: item.layoutHeight * mapping.scale,
                scale: mapping.scale
            });
        }
        return result;
    }

    function cardAt(x: real, y: real): var {
        const items = root.boxes;
        for (let i = items.length - 1; i >= 0; i--) {
            const item = items[i];
            if (x >= item.x && x <= item.x + item.width && y >= item.y && y <= item.y + item.height)
                return item;
        }
        return null;
    }

    /// A display may not float free of the others. A neighbour's side is
    /// magnetic: `sideLimit` is how close the pointer has to be before it
    /// sticks, while `alignLimit` makes left/right or top/bottom/centre
    /// alignment an offer rather than a hard lock. Positions that would
    /// overlap another display are skipped, so three or more screens still
    /// form one connected layout.
    function snapPosition(box: var, x: int, y: int, options: var): var {
        const settings = options ?? {};
        const sideLimit = settings.sideLimit ?? Infinity;
        const alignLimit = settings.alignLimit ?? 0;
        const candidates = [];
        const overlapsAnother = (candidateX, candidateY) => {
            for (let i = 0; i < root.boxes.length; i++) {
                const other = root.boxes[i];
                if (other.name === box.name)
                    continue;
                const overlapX = Math.min(candidateX + box.layoutWidth, other.layoutX + other.layoutWidth) - Math.max(candidateX, other.layoutX);
                const overlapY = Math.min(candidateY + box.layoutHeight, other.layoutY + other.layoutHeight) - Math.max(candidateY, other.layoutY);
                if (overlapX > 1 && overlapY > 1)
                    return true;
            }
            return false;
        };

        const chooseAlignment = (rawPerp, rawStart, rawSize, otherStart, otherSize, alignments) => {
            const rawOverlap = Math.min(rawStart + rawSize, otherStart + otherSize) - Math.max(rawStart, otherStart);
            let nearest = alignments[0];
            let nearestDistance = Infinity;
            for (let i = 0; i < alignments.length; i++) {
                const distance = Math.abs(alignments[i] - rawPerp);
                if (distance < nearestDistance) {
                    nearestDistance = distance;
                    nearest = alignments[i];
                }
            }

            if (nearestDistance <= alignLimit)
                return { value: Math.round(nearest), distance: nearestDistance };
            if (rawOverlap >= 1)
                return { value: Math.round(rawPerp), distance: 0 };
            if (sideLimit === Infinity)
                return { value: Math.round(nearest), distance: nearestDistance };
            return null;
        };

        const push = (sideDistance, candidateX, candidateY, alignmentDistance) => {
            if (sideDistance > sideLimit)
                return;
            if (overlapsAnother(candidateX, candidateY))
                return;
            candidates.push({
                x: candidateX,
                y: candidateY,
                sideDistance: sideDistance,
                alignmentDistance: alignmentDistance
            });
        };

        for (let i = 0; i < root.boxes.length; i++) {
            const other = root.boxes[i];
            if (other.name === box.name)
                continue;
            const otherRight = other.layoutX + other.layoutWidth;
            const otherBottom = other.layoutY + other.layoutHeight;
            const xAlignments = [other.layoutX, otherRight - box.layoutWidth, other.layoutX + (other.layoutWidth - box.layoutWidth) / 2];
            const yAlignments = [other.layoutY, otherBottom - box.layoutHeight, other.layoutY + (other.layoutHeight - box.layoutHeight) / 2];
            const leftX = other.layoutX - box.layoutWidth;
            const rightX = otherRight;
            const topY = other.layoutY - box.layoutHeight;
            const bottomY = otherBottom;

            const leftDistance = Math.abs(x - leftX);
            if (leftDistance <= sideLimit) {
                const alignment = chooseAlignment(y, y, box.layoutHeight, other.layoutY, other.layoutHeight, yAlignments);
                if (alignment !== null)
                    push(leftDistance, Math.round(leftX), alignment.value, alignment.distance);
            }

            const rightDistance = Math.abs(x - rightX);
            if (rightDistance <= sideLimit) {
                const alignment = chooseAlignment(y, y, box.layoutHeight, other.layoutY, other.layoutHeight, yAlignments);
                if (alignment !== null)
                    push(rightDistance, Math.round(rightX), alignment.value, alignment.distance);
            }

            const topDistance = Math.abs(y - topY);
            if (topDistance <= sideLimit) {
                const alignment = chooseAlignment(x, x, box.layoutWidth, other.layoutX, other.layoutWidth, xAlignments);
                if (alignment !== null)
                    push(topDistance, alignment.value, Math.round(topY), alignment.distance);
            }

            const bottomDistance = Math.abs(y - bottomY);
            if (bottomDistance <= sideLimit) {
                const alignment = chooseAlignment(x, x, box.layoutWidth, other.layoutX, other.layoutWidth, xAlignments);
                if (alignment !== null)
                    push(bottomDistance, alignment.value, Math.round(bottomY), alignment.distance);
            }
        }

        let best = null;
        let bestDistance = Infinity;
        for (const candidate of candidates) {
            const distance = candidate.sideDistance + candidate.alignmentDistance;
            if (distance < bestDistance) {
                bestDistance = distance;
                best = candidate;
            }
        }

        if (best === null)
            return { x: x, y: y };
        return { x: Math.round(best.x), y: Math.round(best.y) };
    }

    function settlePlacement(box: var, x: real, y: real): var {
        return root.snapPosition(box, Math.round(x), Math.round(y), {
            sideLimit: Infinity,
            alignLimit: 6 / Math.max(root.dragScale, 0.0001)
        });
    }

    Layout.fillWidth: true
    implicitHeight: root.previewHeight + root.footerHeight

    Behavior on draggedX {
        enabled: root.dragAnimationEnabled

        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Behavior on draggedY {
        enabled: root.dragAnimationEnabled

        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Connections {
        function onOutputsChanged(): void {
            if (root.pressActive)
                return;
            root.draggedName = "";
            dragSettleTimer.stop();
        }

        target: Displays
    }

    Timer {
        id: dragSettleTimer

        interval: 2500
        onTriggered: {
            if (!root.pressActive)
                root.draggedName = "";
        }
    }

    StyledRect {
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surfaceContainer
        border.width: 0
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.boxes.length === 0
        text: qsTr("No active displays")
        color: Colours.palette.m3onSurfaceVariant
        font: NexusStyle.secondaryFont
        z: 1
    }

    RowLayout {
        id: actionRow

        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Tokens.padding.small
        anchors.rightMargin: Tokens.padding.small
        spacing: Tokens.spacing.extraSmall
        z: 4

        TextButton {
            text: qsTr("Identify")
            type: TextButton.Text
            font: NexusStyle.secondaryFont
            horizontalPadding: Tokens.padding.medium
            verticalPadding: Tokens.padding.extraSmall
            onClicked: root.identifyRequested()
        }

        TextButton {
            text: qsTr("Detect")
            type: TextButton.Text
            font: NexusStyle.secondaryFont
            horizontalPadding: Tokens.padding.medium
            verticalPadding: Tokens.padding.extraSmall
            onClicked: root.detectRequested()
        }
    }

    Loader {
        id: footerLoader

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Tokens.padding.small
        anchors.rightMargin: Tokens.padding.small
        anchors.bottomMargin: Tokens.padding.small
        height: item !== null ? item.implicitHeight : 0
        active: root.footerActive && root.footer !== null
        sourceComponent: root.footer
        visible: root.hasFooter
        z: 4
    }

    StyledRect {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerLoader.top
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        height: 1
        color: Colours.palette.m3outlineVariant
        opacity: 0.5
        visible: root.hasFooter
        z: 4
    }

    Repeater {
        model: root.outputs

        Item {
            id: displayItem

            required property var modelData

            readonly property var box: root.boxes.find(candidate => candidate.name === String(displayItem.modelData.name)) ?? null
            readonly property bool selected: displayItem.box !== null && displayItem.box.name === root.selectedOutput

            visible: displayItem.box !== null
            x: displayItem.box ? displayItem.box.x : 0
            y: displayItem.box ? displayItem.box.y : 0
            width: displayItem.box ? displayItem.box.width : 0
            height: displayItem.box ? displayItem.box.height : 0
            z: displayItem.box !== null && displayItem.box.name === root.draggedName ? 2 : 1

            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.medium
                color: displayItem.selected ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest
                border.width: displayItem.selected ? 2 : 1
                border.color: displayItem.selected ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

                StyledText {
                    id: numberLabel

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: parent.height > 86 ? -8 : 0
                    text: displayItem.box ? displayItem.box.number : ""
                    color: displayItem.selected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    font.pointSize: Math.max(18, Math.min(42, parent.height * 0.32))
                    font.weight: Font.Bold
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: numberLabel.bottom
                    width: Math.max(0, parent.width - Tokens.padding.small * 2)
                    visible: parent.height > 86 && parent.width > 90
                    text: displayItem.box ? displayItem.box.label : ""
                    color: displayItem.selected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    font: NexusStyle.secondaryFont
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }
    }

    MouseArea {
        id: dragArea

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        preventStealing: true
        cursorShape: !root.interactive ? Qt.ArrowCursor : root.pressActive ? Qt.ClosedHandCursor : root.hoveredName.length > 0 ? Qt.OpenHandCursor : Qt.ArrowCursor
        z: 3

        onPositionChanged: mouse => {
            if (!root.pressActive) {
                const hovered = root.cardAt(mouse.x, mouse.y);
                root.hoveredName = hovered ? hovered.name : "";
                return;
            }
            if (!root.dragMoved && Math.hypot(mouse.x - root.pressX, mouse.y - root.pressY) < 4)
                return;

            root.dragMoved = true;
            const box = root.boxes.find(candidate => candidate.name === root.draggedName) ?? null;
            if (!box)
                return;

            const rawX = Math.round(root.dragOriginalX + (mouse.x - root.pressX) / root.dragScale);
            const rawY = Math.round(root.dragOriginalY + (mouse.y - root.pressY) / root.dragScale);
            const settled = root.settlePlacement(box, rawX, rawY);
            root.dragTargetX = settled.x;
            root.dragTargetY = settled.y;
            root.draggedX = settled.x;
            root.draggedY = settled.y;
            root.hoveredName = root.draggedName;
        }

        onPressed: mouse => {
            const box = root.cardAt(mouse.x, mouse.y);
            if (!box || !root.interactive)
                return;

            root.displaySelected(box.name);
            root.dragAnimationEnabled = false;
            root.dragScale = Math.max(root.mappingFor(root.layoutItems(root.draggedName, root.draggedX, root.draggedY)).scale, 0.0001);
            root.draggedName = box.name;
            root.dragOriginalX = box.layoutX;
            root.dragOriginalY = box.layoutY;
            root.draggedX = box.layoutX;
            root.draggedY = box.layoutY;
            root.dragTargetX = box.layoutX;
            root.dragTargetY = box.layoutY;
            root.pressX = mouse.x;
            root.pressY = mouse.y;
            root.dragMoved = false;
            root.pressActive = true;
            root.hoveredName = box.name;
            Qt.callLater(() => root.dragAnimationEnabled = true);
        }

        onReleased: mouse => {
            if (!root.pressActive)
                return;

            root.pressActive = false;
            if (root.dragMoved) {
                const moved = Math.abs(root.dragTargetX - root.dragOriginalX) + Math.abs(root.dragTargetY - root.dragOriginalY);
                if (moved > 2) {
                    root.displayMoved(root.draggedName, Math.round(root.dragTargetX), Math.round(root.dragTargetY));
                    dragSettleTimer.restart();
                } else {
                    root.draggedName = "";
                }
            } else {
                root.draggedName = "";
            }
            root.dragMoved = false;
            const hovered = root.cardAt(mouse.x, mouse.y);
            root.hoveredName = hovered ? hovered.name : "";
        }

        onExited: {
            if (!root.pressActive)
                root.hoveredName = "";
        }

        onCanceled: {
            root.pressActive = false;
            root.dragMoved = false;
            root.draggedName = "";
            root.dragAnimationEnabled = false;
            root.hoveredName = "";
        }
    }
}
