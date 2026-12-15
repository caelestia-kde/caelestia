pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import "WindowAnimationSets.js" as AnimSets

// Animated miniature of the window animations a preset turns on: the window
// opens, minimizes to its dock icon, comes back and closes again with the same
// curve and timing KWin uses. Nothing here changes the compositor; the page
// applies the preset and this only shows what it will look like.
StyledRect {
    id: root

    property string animationSet: "smooth"
    property real elapsed: 0
    property bool _playing: false

    readonly property var spec: AnimSets.spec(root.animationSet)
    readonly property bool animated: root.spec.openClose !== "none" || root.spec.minimize !== "none"
    readonly property int openMs: Math.max(1, Number(root.spec.duration))
    readonly property int minimizeMs: Math.max(1, AnimSets.minimizeDuration(root.spec.minimize))
    readonly property int holdMs: 300
    readonly property int cycleMs: Math.max(1, root.openMs * 2 + root.minimizeMs * 2 + root.holdMs * 4)
    readonly property int dockIconSize: 22
    readonly property int dockGap: 9
    readonly property int dockCount: 4
    readonly property int dockSlot: 0
    readonly property int dockMargin: Tokens.spacing.medium
    readonly property var staticFrame: ({
            labelKey: "appear",
            opacity: 1,
            openScale: 1,
            collapse: 0,
            dx: 0,
            dy: 0,
            slide: 0,
            rotation: 0,
            glow: 0
        })
    readonly property var frame: root.animated ? root.frameAt(root.elapsed) : root.staticFrame
    readonly property string phaseText: root.animated ? root.phaseLabel(root.frame.labelKey) : qsTr("Animation is off")

    function replay(): void {
        root.elapsed = 0;
        root._playing = false;
        if (root.visible && root.animated)
            Qt.callLater(() => {
                root._playing = true;
            });
    }

    // Every phase is a pure function of the cycle position, so the preview and
    // the label above it always describe the same frame.
    function frameAt(position: real): var {
        const openMs = root.openMs;
        const minimizeMs = root.minimizeMs;
        const holdMs = root.holdMs;
        const total = root.cycleMs;
        const time = ((position % total) + total) % total;
        const segments = [
            ["appear", openMs],
            ["holdOpen", holdMs],
            ["minimize", minimizeMs],
            ["holdMinimized", holdMs],
            ["restore", minimizeMs],
            ["holdRestored", holdMs],
            ["close", openMs],
            ["gap", holdMs]
        ];

        let offset = 0;
        let key = "gap";
        let progress = 1;
        for (let i = 0; i < segments.length; i++) {
            const length = segments[i][1];
            if (time < offset + length) {
                key = segments[i][0];
                progress = (time - offset) / Math.max(1, length);
                break;
            }
            offset += length;
        }

        const clamp = v => Math.max(0, Math.min(1, v));
        const easeOutCubic = v => 1 - Math.pow(1 - clamp(v), 3);
        const easeInCubic = v => Math.pow(clamp(v), 3);
        const p = clamp(progress);
        const state = {
            labelKey: "appear",
            opacity: 1,
            openScale: 1,
            collapse: 0,
            dx: 0,
            dy: 0,
            slide: 0,
            rotation: 0,
            glow: 0
        };

        switch (key) {
        case "appear": {
            state.labelKey = "appear";
            if (root.spec.openClose === "scale") {
                const eased = easeOutCubic(p);
                state.opacity = eased;
                state.openScale = 0.86 + 0.14 * eased;
            } else if (root.spec.openClose === "glide") {
                const eased = easeOutCubic(p);
                state.opacity = eased;
                state.slide = (1 - eased) * 0.22;
            } else if (root.spec.openClose === "fade") {
                state.opacity = p;
            }
            break;
        }

        case "holdOpen":
        case "holdRestored": {
            state.labelKey = key === "holdOpen" ? "appear" : "restore";
            break;
        }

        case "minimize": {
            state.labelKey = "minimize";
            const eased = easeInCubic(p);
            state.collapse = eased;
            state.dy = eased;
            state.opacity = 1 - eased;
            if (root.spec.minimize === "magiclamp") {
                state.dx = p * p;
                state.rotation = -6 * p * p;
                state.glow = p;
            } else {
                state.dx = eased;
            }
            break;
        }

        case "holdMinimized": {
            state.labelKey = "minimize";
            state.opacity = 0;
            state.collapse = 1;
            state.dx = 1;
            state.dy = 1;
            state.glow = root.spec.minimize === "magiclamp" ? 1 : 0;
            break;
        }

        case "restore": {
            state.labelKey = "restore";
            const eased = easeOutCubic(p);
            state.collapse = 1 - eased;
            state.dy = 1 - eased;
            state.opacity = eased;
            if (root.spec.minimize === "magiclamp") {
                state.dx = (1 - p) * (1 - p);
                state.rotation = -6 * (1 - p) * (1 - p);
                state.glow = 1 - p;
            } else {
                state.dx = 1 - eased;
            }
            break;
        }

        case "close": {
            state.labelKey = "close";
            if (root.spec.openClose === "scale") {
                const eased = easeInCubic(p);
                state.opacity = 1 - eased;
                state.openScale = 1 - 0.14 * eased;
            } else if (root.spec.openClose === "glide") {
                state.opacity = 1 - p;
                state.slide = easeInCubic(p) * 0.22;
            } else if (root.spec.openClose === "fade") {
                state.opacity = 1 - p;
            } else {
                state.opacity = 0;
            }
            break;
        }

        case "gap": {
            state.labelKey = "close";
            state.opacity = 0;
            break;
        }
        }

        return state;
    }

    function phaseLabel(key: string): string {
        switch (key) {
        case "appear":
            return qsTr("Appear");
        case "minimize":
            return qsTr("Minimize");
        case "restore":
            return qsTr("Restore");
        case "close":
            return qsTr("Close");
        default:
            return qsTr("Idle");
        }
    }

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2
    radius: Tokens.rounding.extraLarge
    color: Colours.tPalette.m3surfaceContainer

    Component.onCompleted: root.replay()

    onAnimationSetChanged: Qt.callLater(root.replay)

    onAnimatedChanged: Qt.callLater(root.replay)

    onVisibleChanged: {
        if (root.visible)
            Qt.callLater(root.replay);
        else
            root._playing = false;
    }

    NumberAnimation {
        id: cycle

        target: root
        property: "elapsed"
        from: 0
        to: Math.max(1, root.cycleMs)
        duration: Math.max(1, root.cycleMs)
        loops: Animation.Infinite
        running: root._playing && Tokens.anim.enabled
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: qsTr("Animation Preview")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.medium
                elide: Text.ElideRight
            }

            StyledRect {
                implicitWidth: phaseChip.implicitWidth + Tokens.padding.medium * 1.5
                implicitHeight: phaseChip.implicitHeight + Tokens.padding.extraSmall * 2
                radius: Tokens.rounding.small
                color: Colours.layer(Colours.palette.m3surfaceVariant, 2)

                StyledText {
                    id: phaseChip

                    anchors.centerIn: parent
                    text: root.phaseText
                    color: Colours.palette.m3onSurfaceVariant
                    font: NexusStyle.secondaryFont
                }
            }

            IconButton {
                icon: "replay"
                type: IconButton.Text
                accessibleName: qsTr("Replay animation")
                onClicked: root.replay()
            }
        }

        StyledClippingRect {
            id: desktop

            readonly property point minimizeTarget: Qt.point(
                    Math.round(width / 2 - (root.dockCount * root.dockIconSize + (root.dockCount - 1) * root.dockGap) / 2
                        + root.dockSlot * (root.dockIconSize + root.dockGap) + root.dockIconSize / 2),
                    Math.round(height - root.dockMargin - root.dockIconSize / 2))

            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(width * 9 / 16)
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow
            clip: true

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Qt.alpha(Colours.palette.m3primary, 0.07)
                    }
                    GradientStop {
                        position: 1.0
                        color: Qt.alpha(Colours.palette.m3primary, 0.0)
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: desktop.radius
                color: "transparent"
                border.width: 1
                border.color: Qt.alpha(Colours.palette.m3outline, 0.32)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: root.dockMargin
                spacing: root.dockGap

                Repeater {
                    model: root.dockCount

                    delegate: Rectangle {
                        id: dockIcon

                        required property int index

                        readonly property bool target: dockIcon.index === root.dockSlot
                        readonly property real highlight: dockIcon.target ? root.frame.glow : 0

                        width: root.dockIconSize
                        height: root.dockIconSize
                        radius: Tokens.rounding.small
                        color: dockIcon.highlight > 0
                            ? Qt.alpha(Colours.palette.m3primary, 0.45 + 0.55 * dockIcon.highlight)
                            : Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.24)
                        border.width: dockIcon.highlight > 0.01 ? 1 : 0
                        border.color: Qt.alpha(Colours.palette.m3primary, 0.9 * dockIcon.highlight)
                        scale: 1 + dockIcon.highlight * 0.3
                        transformOrigin: Item.Center

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.round(parent.width * 0.42)
                            height: width
                            radius: Tokens.rounding.full
                            color: dockIcon.highlight > 0.01
                                ? Colours.palette.m3onPrimary
                                : Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.55)
                        }
                    }
                }
            }

            Item {
                id: window

                readonly property real iconScale: root.dockIconSize / Math.max(1, window.width)
                readonly property point baseCentre: Qt.point(desktop.width / 2, desktop.height / 2)

                width: Math.round(desktop.width * 0.58)
                height: Math.round(desktop.height * 0.58)
                x: Math.round(desktop.width / 2 - width / 2 + root.frame.dx * (desktop.minimizeTarget.x - window.baseCentre.x))
                y: Math.round(desktop.height / 2 - height / 2 + root.frame.dy * (desktop.minimizeTarget.y - window.baseCentre.y) + root.frame.slide * desktop.height)
                opacity: root.frame.opacity
                visible: root.frame.opacity > 0.01
                rotation: root.frame.rotation
                scale: root.frame.openScale * (1 - (1 - window.iconScale) * root.frame.collapse)
                transformOrigin: Item.Center

                StyledRect {
                    anchors.fill: parent
                    radius: Tokens.rounding.medium
                    color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
                    border.width: 1
                    border.color: Qt.alpha(Colours.palette.m3outline, 0.55)
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: Math.round(parent.height * 0.22)
                    topLeftRadius: Tokens.rounding.medium
                    topRightRadius: Tokens.rounding.medium
                    color: Qt.alpha(Colours.palette.m3primary, 0.22)
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: Math.round(parent.width * 0.06)
                    anchors.verticalCenter: parent.top
                    anchors.verticalCenterOffset: Math.round(parent.height * 0.11)
                    spacing: Math.max(2, Math.round(parent.width * 0.018))

                    Repeater {
                        model: 3

                        delegate: Rectangle {
                            required property int index

                            width: Math.max(3, Math.round(window.width * 0.026))
                            height: width
                            radius: Tokens.rounding.full
                            color: index === 0
                                ? Colours.palette.m3primary
                                : index === 1
                                    ? Colours.palette.m3secondary
                                    : Colours.palette.m3tertiary
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: Math.round(parent.height * 0.36)
                    anchors.leftMargin: Math.round(parent.width * 0.08)
                    anchors.rightMargin: Math.round(parent.width * 0.12)
                    spacing: Math.max(4, Math.round(parent.height * 0.08))

                    Repeater {
                        model: [0.72, 0.52, 0.38]

                        delegate: Rectangle {
                            required property real modelData

                            width: Math.round(parent.width * modelData)
                            height: Math.max(3, Math.round(window.height * 0.06))
                            radius: Tokens.rounding.full
                            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.30)
                        }
                    }
                }
            }

            TapHandler {
                onTapped: root.replay()
            }
        }
    }
}
