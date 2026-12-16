pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus

FocusScope {
    id: root

    required property DrawerVisibilities visibilities

    readonly property var options: Displays.multipleModeOptions()
    readonly property int optionCount: options.length
    readonly property int horizontalPadding: Tokens.padding.large
    readonly property int topPadding: root.horizontalPadding
    readonly property int bottomPadding: Tokens.padding.small
    /// Center-aligned hero: one large item in the middle and two items of the
    /// Material small-item width (40–56dp) at its sides.
    readonly property int largeCardWidth: 240
    readonly property int smallCardWidth: 56
    readonly property int cardHeight: 180
    readonly property int cardSpacing: Tokens.spacing.small
    readonly property int headerSpacing: Tokens.spacing.small
    /// Enough slots to keep the carousel effectively endless while its
    /// content stays a normal size for the scene graph.
    readonly property int slotCount: 20000
    readonly property int baseSlot: Math.floor((slotCount / 2) / Math.max(1, optionCount)) * Math.max(1, optionCount)
    readonly property int selectedSlot: root.baseSlot + Visibilities.displaySelection

    function optionAt(index: int): var {
        if (root.optionCount === 0)
            return null;
        return root.options[((index % root.optionCount) + root.optionCount) % root.optionCount];
    }

    function activate(optionIndex: int): void {
        const option = root.optionAt(optionIndex);
        if (!option)
            return;
        Visibilities.setDisplaySelection(optionIndex);
        Displays.applyMultipleModeValue(option.value);
        // The quick menu commits the choice at once; the timed revert prompt
        // belongs to the Nexus display page.
        Displays.keepLayout();
        root.visibilities.display = false;
    }

    implicitHeight: root.topPadding + header.implicitHeight + root.headerSpacing + root.cardHeight + root.bottomPadding
    focus: true

    onVisibleChanged: {
        if (visible)
            Qt.callLater(forceActiveFocus);
    }
    Component.onCompleted: Qt.callLater(forceActiveFocus)

    Keys.onPressed: event => {
        if (root.optionCount === 0) {
            event.accepted = false;
            return;
        }

        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            Visibilities.selectDisplayRelative(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            Visibilities.selectDisplayRelative(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.activate(Visibilities.displayOptionIndex);
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            root.visibilities.display = false;
            event.accepted = true;
        } else {
            event.accepted = false;
        }
    }

    RowLayout {
        id: header

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        anchors.topMargin: root.topPadding
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            text: qsTr("Displays")
            font: Tokens.font.title.small
            elide: Text.ElideRight
        }

        IconButton {
            Layout.alignment: Qt.AlignVCenter
            icon: "settings"
            font: Tokens.font.icon.medium
            type: IconButton.Tonal
            isRound: true
            accessibleName: qsTr("Display settings")
            inactiveColour: Colours.tPalette.m3surfaceContainerHigh
            inactiveOnColour: Colours.palette.m3onSurfaceVariant
            onClicked: {
                WindowFactory.create(null, {
                    initialPageIdx: "displays",
                    initialSubPage: "displays"
                });
                root.visibilities.display = false;
            }
        }
    }

    ListView {
        id: carousel

        property int syncIndex: root.selectedSlot

        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        anchors.top: header.bottom
        anchors.topMargin: root.headerSpacing
        height: root.cardHeight
        clip: true
        orientation: ListView.Horizontal
        spacing: root.cardSpacing
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        snapMode: ListView.SnapToItem
        preferredHighlightBegin: (width - root.largeCardWidth) / 2
        preferredHighlightEnd: (width + root.largeCardWidth) / 2
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: Tokens.anim.durations.expressiveFastSpatial
        cacheBuffer: 4000
        model: root.slotCount

        onSyncIndexChanged: currentIndex = syncIndex
        Component.onCompleted: {
            Qt.callLater(() => {
                currentIndex = root.selectedSlot;
                positionViewAtIndex(currentIndex, ListView.Center);
            });
        }

        delegate: Item {
            id: slot

            required property int index
            readonly property var option: root.optionAt(index)
            readonly property bool selected: index === root.selectedSlot

            width: slot.selected ? root.largeCardWidth : root.smallCardWidth
            height: root.cardHeight
            z: slot.selected ? 1 : 0

            Behavior on width {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            Rectangle {
                id: card

                anchors.fill: parent
                radius: Tokens.rounding.extraLarge
                color: slot.selected
                    ? Colours.palette.m3secondaryContainer
                    : Colours.palette.m3surfaceContainerHigh

                Behavior on color {
                    CAnim {}
                }

                StateLayer {
                    anchors.fill: parent
                    radius: card.radius
                    topLeftRadius: card.radius
                    topRightRadius: card.radius
                    bottomLeftRadius: card.radius
                    bottomRightRadius: card.radius
                    color: Colours.palette.m3onSurface

                    onClicked: root.activate(slot.index)
                }

                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall
                    visible: slot.selected

                    StyledText {
                        Layout.fillWidth: true
                        text: slot.option?.text ?? ""
                        color: slot.selected
                            ? Colours.palette.m3onSecondaryContainer
                            : Colours.palette.m3onSurface
                        font: Tokens.font.label.builders.medium.size(11).build()
                        wrapMode: Text.NoWrap
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: (slot.option?.description ?? "").length > 0
                        text: slot.option?.description ?? ""
                        color: slot.selected
                            ? Colours.palette.m3onSecondaryContainer
                            : Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.builders.small.size(8).build()
                        wrapMode: Text.NoWrap
                        maximumLineCount: 1
                        elide: Text.ElideRight
                    }
                }

                ModeIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: slot.selected ? -Tokens.spacing.small : 0
                    icon: slot.option?.icon ?? ""
                    value: slot.option?.value ?? ""
                    label: slot.option?.iconText ?? ""
                    iconScale: slot.selected ? 1.6 : 0.9
                    selected: slot.selected
                    colour: slot.selected
                        ? Colours.palette.m3onSecondaryContainer
                        : Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
