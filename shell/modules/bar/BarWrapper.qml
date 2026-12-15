pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.bar.popouts as BarPopouts

Item {
    id: root

    required property ShellScreen screen
    Config.screen: screen.name
    required property DrawerVisibilities visibilities
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen
    readonly property bool disabled: Strings.testRegexList(Config.bar.excludedScreens, screen.name)
    readonly property string position: Config.bar.position
    readonly property bool isIsland: Config.bar.islands
    readonly property int islandMargin: isIsland ? Tokens.spacing.extraLarge : 0
    readonly property real barScale: Math.max(0.6, !isNaN(Config.bar.scale) ? Config.bar.scale : 1.0)
    readonly property int padding: Math.max(Tokens.padding.small, Config.border.thickness)
    readonly property int contentWidth: Math.round(Tokens.sizes.bar.innerWidth * barScale) + padding * 2
    readonly property Item osIconItem: content.item?.osIconItem ?? null
    readonly property bool dodgeEnabled: Config.bar.dodgeWindows && Config.bar.persistent && !disabled
    readonly property rect dodgeRect: {
        const ox = screen.x ?? 0;
        const oy = screen.y ?? 0;
        const totalDepth = contentWidth + islandMargin;
        if (position === "top")
            return Qt.rect(ox, oy, screen.width, totalDepth);
        if (position === "bottom")
            return Qt.rect(ox, oy + screen.height - totalDepth, screen.width, totalDepth);
        if (position === "left")
            return Qt.rect(ox, oy, totalDepth, screen.height);
        return Qt.rect(ox + screen.width - totalDepth, oy, totalDepth, screen.height);
    }
    readonly property var _dodgeWatchWindowList: (true) ? Kwin.windowList : null
    readonly property var _dodgeWatchActiveWindow: (true) ? Kwin.activeWindow : null
    readonly property int _dodgeWatchActiveId: (true) ? Kwin.activeWsId : -1
    readonly property var _dodgeWatchActiveByOutput: (true) ? Kwin.activeByOutput : null
    readonly property bool dodging: {
        // Reading these tracked props here makes QML invalidate this binding
        // when windowList, activeWindow, activeId, or per-screen workspace changes.
        void _dodgeWatchWindowList;
        void _dodgeWatchActiveWindow;
        void _dodgeWatchActiveId;
        void _dodgeWatchActiveByOutput;
        return dodgeEnabled && Kwin.hasWindowOverlapping(screen.name, dodgeRect.x, dodgeRect.y, dodgeRect.width, dodgeRect.height, Config.bar.dodgeFocusedOnly);
    }

    readonly property bool keptOpen: Config.bar.persistent && !dodging
    readonly property int exclusiveZone: !disabled && !dodgeEnabled && (Config.bar.persistent || visibilities.bar) ? (contentWidth + islandMargin) : (isIsland ? 0 : Config.border.thickness)
    readonly property int visualThickness: !disabled && (Config.bar.persistent || visibilities.bar || shouldBeVisible || root.visible) ? (contentWidth + islandMargin) : (isIsland ? 0 : Config.border.thickness)
    readonly property bool popoutActiveOnBar: popouts.hasCurrent && (popouts.sourcePanel === "bar" || (!popouts.isDockPanelPopout && popouts.sourcePanel !== "dockPanel"))
    // A popout anchored to the bar keeps it on screen, even over a fullscreen
    // window: hiding the bar under its own menu or preview would strand it.
    // Hovering the revealed bar keeps it there too, so closing a popout (or
    // switching to another one) does not make the bar collapse under the pointer.
    readonly property bool shouldBeVisible: !disabled && !visibilities.overview && (popoutActiveOnBar || pointerHovered || (!fullscreen && (keptOpen || visibilities.bar || hovered || visibilities.launcher)))
    // Written by Interactions from the pointer position: a collapsed bar is
    // invisible and cannot report hover itself, so its reach is computed instead.
    // The timer only covers reports that go stale because no further pointer
    // events arrive, e.g. once a bar item takes the hover.
    property bool pointerInReach: false
    // The actual pointer over the bar, without the reveal latch `hovered` keeps
    // for touch/mouse-edge users. Fullscreen visibility uses this so a stale
    // edge reveal cannot keep the shell out of the fullscreen state.
    readonly property bool pointerHovered: barHover.hovered
    readonly property bool hovered: barHover.hovered || pointerInReach
    readonly property bool isHorizontal: root.position === "top" || root.position === "bottom"
    readonly property int clampedThickness: Math.max(Config.border.minThickness, isHorizontal ? implicitHeight : implicitWidth)
    readonly property int clampedWidth: isHorizontal ? root.width : clampedThickness
    readonly property int clampedHeight: isHorizontal ? clampedThickness : root.height

    function closeTray(): void {
        (content.item as Bar)?.closeTray();
    }
    function checkPopout(y: real): void {
        (content.item as Bar)?.checkPopout(y);
    }
    function resetHover(): void {
        (content.item as Bar)?.resetHover();
    }
    function handleWheel(y: real, angleDelta: point): void {
        (content.item as Bar)?.handleWheel(y, angleDelta);
    }

    // A popout that belongs to the bar cannot outlive it: when the bar goes away
    // (fullscreen over it, overview, excluded screen) a hover preview or context
    // menu would be left floating with nothing above it. Closing it here also
    // covers the launcher closing over a fullscreen window, which is how the bar
    // gets hidden again while a popout was just opened.
    onShouldBeVisibleChanged: {
        if (!shouldBeVisible && root.popoutActiveOnBar && !root.popouts.isDetached)
            root.popouts.hasCurrent = false;
    }

    clip: root.isHorizontal ? root.height < root.contentWidth : root.width < root.contentWidth
    visible: isHorizontal ? height > Config.border.thickness : width > Config.border.thickness
    implicitWidth: isHorizontal ? 0 : ((fullscreen && !popoutActiveOnBar) ? 0 : Config.border.thickness)
    implicitHeight: isHorizontal ? ((fullscreen && !popoutActiveOnBar) ? 0 : Config.border.thickness) : 0
    states: State {
        name: "visible"
        when: root.shouldBeVisible

        PropertyChanges {
            target: root
            implicitWidth: root.isHorizontal ? 0 : root.contentWidth
            implicitHeight: root.isHorizontal ? root.contentWidth : 0
        }
    }
    transitions: [
        Transition {
            from: ""
            to: "visible"

            Anim {
                target: root
                property: root.isHorizontal ? "implicitHeight" : "implicitWidth"
                type: Anim.DefaultSpatial
            }
        },
        Transition {
            from: "visible"
            to: ""

            Anim {
                target: root
                property: root.isHorizontal ? "implicitHeight" : "implicitWidth"
                type: Anim.Emphasized
            }
        }
    ]

    Component {
        id: horizontalBar

        Bar {
            anchors.fill: parent
            anchors.leftMargin: root.padding
            anchors.rightMargin: root.padding
            width: root.contentWidth
            screen: root.screen
            visibilities: root.visibilities
            popouts: root.popouts // qmllint disable incompatible-type
            fullscreen: root.fullscreen
        }
    }
    Component {
        id: verticalBar

        Bar {
            anchors.fill: parent
            anchors.topMargin: root.padding
            anchors.bottomMargin: root.padding
            screen: root.screen
            visibilities: root.visibilities
            popouts: root.popouts // qmllint disable incompatible-type
            fullscreen: root.fullscreen
        }
    }
    Loader {
        id: content

        active: true
        sourceComponent: root.isHorizontal ? horizontalBar : verticalBar
        width: root.isHorizontal ? root.width : root.contentWidth
        height: root.isHorizontal ? root.contentWidth : root.height
        states: [
            State {
                name: "left"
                when: root.position === "left"

                AnchorChanges {
                    target: content
                    anchors.left: undefined
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: undefined
                }
            },
            State {
                name: "right"
                when: root.position === "right"

                AnchorChanges {
                    target: content
                    anchors.left: parent.left
                    anchors.right: undefined
                    anchors.top: parent.top
                    anchors.bottom: undefined
                }
            },
            State {
                name: "top"
                when: root.position === "top"

                AnchorChanges {
                    target: content
                    anchors.left: parent.left
                    anchors.right: undefined
                    anchors.top: undefined
                    anchors.bottom: parent.bottom
                }
            },
            State {
                name: "bottom"
                when: root.position === "bottom"

                AnchorChanges {
                    target: content
                    anchors.left: parent.left
                    anchors.right: undefined
                    anchors.top: parent.top
                    anchors.bottom: undefined
                }
            }
        ]
    }

    Timer {
        id: barUnhoverTimer

        interval: 400
        running: root.pointerInReach && !barHover.hovered
        onTriggered: root.pointerInReach = false
    }
    HoverHandler { id: barHover }
}
