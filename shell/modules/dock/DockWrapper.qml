pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Caelestia
import Caelestia.Config
import Caelestia.Port
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.components.effects
import qs.components.widgets
import qs.services
import qs.utils

Item {
    id: root

    required property ShellScreen screen
    Config.screen: screen.name
    required property DrawerVisibilities visibilities
    required property bool fullscreen
    property var popouts: null

    readonly property bool disabled: !Config.dockPanel.enabled || Strings.testRegexList(Config.dockPanel.excludedScreens, screen.name)
    readonly property string position: Config.dockPanel.position
    readonly property bool isIsland: Config.dockPanel.islands
    readonly property bool isHorizontal: root.position === "top" || root.position === "bottom"
    readonly property int padding: Config.dockPanel.padding
    readonly property int spacing: Config.dockPanel.spacing
    readonly property real itemSize: Math.max(24, Config.dockPanel.size)
    readonly property real iconSize: Math.min(root.itemSize, Math.max(12, Config.dockPanel.iconSize))
    readonly property bool hasLauncher: Config.dockPanel.showLauncherIcon
    readonly property real computedContentSpan: dockList ? dockList.contentSpan : 0
    readonly property int contentThickness: root.itemSize + root.padding * 2
    readonly property int islandMargin: isIsland ? Config.dockPanel.floatingMargin : 0
    readonly property bool dodgeEnabled: Config.dockPanel.dodgeWindows && !Config.dockPanel.persistent && !disabled
    readonly property rect dodgeRect: {
        const ox = screen.x ?? 0;
        const oy = screen.y ?? 0;
        const totalDepth = contentThickness + islandMargin;
        if (position === "top")
            return Qt.rect(ox, oy, screen.width, totalDepth);
        if (position === "bottom")
            return Qt.rect(ox, oy + screen.height - totalDepth, screen.width, totalDepth);
        if (position === "left")
            return Qt.rect(ox, oy, totalDepth, screen.height);
        return Qt.rect(ox + screen.width - totalDepth, oy, totalDepth, screen.height);
    }
    readonly property var _dodgeWatchWindowList: (true) ? DesktopPort.windows.windowList : null
    readonly property var _dodgeWatchActiveWindow: (true) ? DesktopPort.windows.activeWindow : null
    readonly property int _dodgeWatchActiveId: (true) ? DesktopPort.workspaces.activeId : -1
    readonly property var _dodgeWatchActiveByOutput: (true) ? DesktopPort.workspaces.activeByOutput : null
    readonly property bool dodging: {
        void _dodgeWatchWindowList;
        void _dodgeWatchActiveWindow;
        void _dodgeWatchActiveId;
        void _dodgeWatchActiveByOutput;
        return dodgeEnabled && DesktopPort.windows.hasWindowOverlapping(screen.name, dodgeRect.x, dodgeRect.y, dodgeRect.width, dodgeRect.height, Config.dockPanel.dodgeFocusedOnly);
    }

    readonly property bool keptOpen: (Config.dockPanel.persistent || dodgeEnabled) && !dodging
    readonly property int exclusiveZone: Config.dockPanel.reserveSpace && !disabled && !dodgeEnabled && (Config.dockPanel.persistent || visibilities.dockPanel) ? (contentThickness + islandMargin) : (isIsland ? 0 : Config.border.thickness)
    readonly property int visualThickness: !disabled && (Config.dockPanel.persistent || visibilities.dockPanel || shouldBeVisible || root.visible) ? (contentThickness + islandMargin) : (isIsland ? 0 : Config.border.thickness)
    readonly property bool popoutActiveOnDock: Boolean(popouts && (popouts.hasCurrent || popouts.offsetScale < 0.99) && popouts.isDockPanelPopout)
    readonly property int magReach: 0
    readonly property bool shouldBeVisible: !fullscreen && !disabled && !visibilities.overview && (keptOpen || visibilities.dockPanel || hovered || popoutActiveOnDock || (hasLauncher && visibilities.launcher))
    property bool pointerInReach: false
    property bool revealActive: false
    // `hovered` latches the reveal animation for a moment, so it cannot answer "is the
    // pointer here": popouts used it and never closed in the vertical positions.
    readonly property bool pointerHovered: dockHoverTracker.hovered
    readonly property bool hovered: revealActive || pointerHovered
    readonly property bool isLauncherHovered: {
        if (!root.hasLauncher || !dockHoverTracker.hovered)
            return false;
        const p = hoverArea.mapToItem(launcherButton, dockHoverTracker.point.position.x, dockHoverTracker.point.position.y);
        const margin = root.spacing / 2;
        return p.x >= -margin && p.x <= launcherButton.width + margin
            && p.y >= -margin && p.y <= launcherButton.height + margin;
    }
    readonly property int fullLength: (isHorizontal ? screen.width : screen.height) - (isIsland ? Config.dockPanel.floatingMargin * 2 : 0)
    readonly property int defaultLength: Math.min(fullLength, Math.max(root.itemSize + root.padding * 2, Math.round(computedContentSpan + root.padding * 2)))
    readonly property int fixedLength: Math.round(fullLength * Math.max(5, Math.min(100, Config.dockPanel.length)) / 100)
    readonly property int clampedLength: Config.dockPanel.fixedLength ? fixedLength : defaultLength
    readonly property int clampedThickness: Math.max(Config.border.minThickness, isHorizontal ? implicitHeight : implicitWidth)
    readonly property int clampedWidth: isHorizontal ? clampedLength : clampedThickness
    readonly property int clampedHeight: isHorizontal ? clampedThickness : clampedLength

    onXChanged: dockList.schedulePublishMinimizeGeometry()
    onYChanged: dockList.schedulePublishMinimizeGeometry()

    onPointerInReachChanged: {
        if (pointerInReach) {
            unhoverTimer.stop();
            if (Config.dockPanel.autoHideDelay > 0 && !hovered)
                revealDelayTimer.restart();
            else
                revealActive = true;
        } else {
            revealDelayTimer.stop();
            if (revealActive && !dockHoverTracker.hovered)
                unhoverTimer.restart();
        }
    }

    onIsLauncherHoveredChanged: {
        if (isLauncherHovered && root.popouts && root.popouts.is("dockhover"))
            root.popouts.close();
    }

    width: clampedWidth
    height: clampedHeight
    clip: root.isHorizontal ? root.height < root.contentThickness : root.width < root.contentThickness
    visible: !visibilities.overview && (isHorizontal ? height > Math.max(Config.border.thickness, Config.border.minThickness) : width > Math.max(Config.border.thickness, Config.border.minThickness))
    implicitWidth: isHorizontal ? 0 : (fullscreen ? 0 : Config.border.thickness)
    implicitHeight: isHorizontal ? (fullscreen ? 0 : Config.border.thickness) : 0

    states: State {
        name: "visible"
        when: root.shouldBeVisible

        PropertyChanges {
            target: root
            implicitWidth: root.isHorizontal ? 0 : root.contentThickness
            implicitHeight: root.isHorizontal ? root.contentThickness : 0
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


    Item {
        id: content

        anchors.fill: parent

        Item {
            id: container

            anchors.fill: parent

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                enabled: DockManager.dock(root.screen.name, "dockPanel").count > 0

                onClicked: mouse => {
                    if (!root.popouts)
                        return;
                    root.popouts.sourcePanel = "dockPanel";
                    root.popouts.openAt("dockbgcontext", container.mapToItem(null, mouse.x, mouse.y));
                    mouse.accepted = true;
                }
            }

            Item {
                id: hoverArea

                z: 1000
                anchors.fill: parent

                HoverHandler {
                    id: dockHoverTracker
                }
            }

            Item {
                id: innerArea

                width: root.isHorizontal ? parent.width - root.padding * 2 : root.contentThickness - root.padding * 2
                height: root.isHorizontal ? root.contentThickness - root.padding * 2 : parent.height - root.padding * 2
                x: root.isHorizontal ? root.padding : (root.position === "left" ? parent.width - width - root.padding : root.padding)
                y: root.isHorizontal ? (root.position === "top" ? parent.height - height - root.padding : root.padding) : root.padding

                Item {
                    id: launcherButton

                    visible: root.hasLauncher
                    width: root.itemSize
                    height: root.itemSize
                    anchors {
                        left: root.isHorizontal ? parent.left : undefined
                        top: !root.isHorizontal ? parent.top : undefined
                        verticalCenter: root.isHorizontal ? parent.verticalCenter : undefined
                        horizontalCenter: !root.isHorizontal ? parent.horizontalCenter : undefined
                    }

                    StateLayer {
                        id: launcherState

                        anchors.fill: parent
                        radius: Tokens.rounding.medium
                        acceptedButtons: Qt.LeftButton | Qt.RightButton

                        onEntered: {
                            if (root.popouts && root.popouts.is("dockhover"))
                                root.popouts.close();
                        }

                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                if (!root.popouts)
                                    return;
                                root.popouts.sourcePanel = "dockPanel";
                                root.popouts.toggle("osiconcontext", launcherButton);
                                return;
                            }
                            Visibilities.toggleLauncher("");
                        }
                    }

                    Loader {
                        anchors.centerIn: parent
                        sourceComponent: {
                            if (SysInfo.isDefaultLogo) {
                                return caelestiaLogo;
                            } else if (GlobalConfig.general.logo && GlobalConfig.general.logo !== "caelestia") {
                                return customIcon;
                            } else {
                                return distroIcon;
                            }
                        }
                    }

                    Component {
                        id: caelestiaLogo

                        Logo {
                            width: root.iconSize
                            height: root.iconSize
                        }
                    }

                    Component {
                        id: distroIcon

                        ColouredIcon {
                            source: SysInfo.osLogo
                            implicitSize: root.iconSize
                            colour: Colours.palette.m3tertiary
                        }
                    }

                    Component {
                        id: customIcon

                        Loader {
                            sourceComponent: SysInfo.recolourCustomLogo ? colouredIconComponent : iconImageComponent
                        }
                    }

                    Component {
                        id: colouredIconComponent

                        ColouredIcon {
                            source: SysInfo.osLogo
                            implicitSize: Math.round(root.iconSize * (SysInfo.customLogoSize / 100))
                            colour: Colours.palette.m3tertiary
                        }
                    }

                    Component {
                        id: iconImageComponent

                        IconImage {
                            source: SysInfo.osLogo
                            implicitWidth: Math.round(root.iconSize * (SysInfo.customLogoSize / 100))
                            implicitHeight: Math.round(root.iconSize * (SysInfo.customLogoSize / 100))
                        }
                    }
                }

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

                    readonly property real crossMargin: Math.ceil(root.itemSize * Math.max(1, Config.dockPanel.maxMagnification))
                    readonly property real mainX: (root.isHorizontal && launcherButton.visible) ? (launcherButton.width + root.spacing) : 0
                    readonly property real mainY: (!root.isHorizontal && launcherButton.visible) ? (launcherButton.height + root.spacing) : 0

                    x: root.isHorizontal ? mainX : (root.position === "left" ? 0 : -crossMargin)
                    y: root.isHorizontal ? (root.position === "top" ? 0 : -crossMargin) : mainY
                    width: root.isHorizontal ? (parent.width - mainX) : (parent.width + crossMargin)
                    height: root.isHorizontal ? (parent.height + crossMargin) : (parent.height - mainY)
                    clip: dockList.interactive

                    DockListView {
                        id: dockList

                        x: root.isHorizontal ? 0 : (root.position === "left" ? 0 : listClip.crossMargin)
                        y: root.isHorizontal ? (root.position === "top" ? 0 : listClip.crossMargin) : 0
                        width: root.isHorizontal ? listClip.width : innerArea.width
                        height: root.isHorizontal ? innerArea.height : listClip.height

                        screenName: root.screen.name
                        source: "dockPanel"
                        configNode: Config.dockPanel
                        itemSize: root.itemSize
                        iconSize: root.iconSize
                        spacing: root.spacing
                        position: root.position
                        launcherVisible: root.hasLauncher
                        launcherInGrid: false
                        popouts: root.popouts
                        pointerArea: hoverArea
                        pointerActive: dockHoverTracker.hovered
                        scrollActive: dockHoverTracker.hovered
                        pointerPosition: dockHoverTracker.hovered ? Qt.point(dockHoverTracker.point.position.x, dockHoverTracker.point.position.y) : Qt.point(0, 0)
                        publishEnabled: true
                        scrollBarMargin: -2
                    }
                }
            }
        }
    }

    Timer {
        id: revealDelayTimer

        interval: Math.max(0, Config.dockPanel.autoHideDelay)
        onTriggered: root.revealActive = true
    }

    Timer {
        id: unhoverTimer

        interval: 400
        onTriggered: {
            if (!root.pointerInReach && !dockHoverTracker.hovered)
                root.revealActive = false;
        }
    }

    Connections {
        function onHoveredChanged(): void {
            if (dockHoverTracker.hovered) {
                unhoverTimer.stop();
            } else if (!root.pointerInReach && root.revealActive) {
                unhoverTimer.restart();
            }
        }

        target: dockHoverTracker
    }

    Connections {
        function onShowOnHoverChanged(): void {
            if (!Config.dockPanel.showOnHover) {
                revealDelayTimer.stop();
                root.revealActive = false;
            }
        }

        target: Config.dockPanel
    }
}
