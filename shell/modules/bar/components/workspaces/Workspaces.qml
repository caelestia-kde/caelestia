pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.services
import "../../../../services/Workspaces.js" as WorkspaceStrip

Item {
    id: root

    required property var bar
    required property ShellScreen screen
    Config.screen: root.screen.name
    readonly property int barThickness: bar.thickness
    readonly property bool animEnabled: Tokens.anim.durations.expressiveDefaultSpatial > 0
    readonly property int startDelay: Math.round(Tokens.anim.durations.expressiveFastEffects * 0.6)
    readonly property int pillStagger: Math.round(Tokens.anim.durations.expressiveFastEffects * 0.45)
    property bool startupStarted: !root.animEnabled
    property bool startupAnimating: root.animEnabled
    property bool startupRevealing: !root.animEnabled
    property bool startupOverlaysVisible: !root.animEnabled
    readonly property bool startupComplete: !root.startupAnimating

    function maybeStartIntro(): void {
        if (root.startupStarted || !root.visible || container.wsIds.length === 0)
            return;
        root.startupStarted = true;
        if (!root.animEnabled) {
            root.startupRevealing = true;
            root.startupOverlaysVisible = true;
            root.startupAnimating = false;
            return;
        }
        startDelayTimer.start();
    }

    onVisibleChanged: root.maybeStartIntro()
    Component.onCompleted: root.maybeStartIntro()

    implicitWidth: container.implicitWidth
    implicitHeight: container.implicitHeight

    Timer {
        id: startDelayTimer

        interval: root.startDelay
        onTriggered: {
            root.startupRevealing = true;
            containerIntroAnim.start();
            overlaysTimer.restart();
        }
    }

    Timer {
        id: overlaysTimer

        interval: Math.min(Math.max(1, container.wsIds.length), 12) * root.pillStagger + Math.round(Tokens.anim.durations.expressiveFastEffects * 0.6)
        onTriggered: {
            root.startupOverlaysVisible = true;
            finishTimer.restart();
        }
    }

    Timer {
        id: finishTimer

        interval: Tokens.anim.durations.expressiveSlowEffects
        onTriggered: root.startupAnimating = false
    }

    ParallelAnimation {
        id: containerIntroAnim

        Anim {
            target: container
            property: "introScale"
            from: 0.86
            to: 1
            type: Anim.DefaultSpatial
        }

        Anim {
            target: container
            property: "introOpacity"
            from: 0
            to: 1
            type: Anim.DefaultEffects
        }
    }

    StyledClippingRect {
        id: container

        readonly property bool isHorizontal: root.bar.isHorizontal
        property var kwinWindowList: DesktopPort.windows.windowList

        readonly property int desktopCount: Math.max(1, DesktopPort.workspaces.list.length)
        readonly property int activeWsId: {
            void DesktopPort.workspaces.activeId;
            void DesktopPort.workspaces.activeByOutput;
            return DesktopPort.workspaces.activeWorkspaceFor(root.screen.name);
        }
        readonly property int shown: Math.max(1, Config.bar.workspaces.shown)
        readonly property var occupied: WorkspaceStrip.occupied(container.desktopCount, container.kwinWindowList, {
            perMonitor: Config.bar.workspaces.perMonitor,
            screenName: root.screen.name,
            isIgnored: w => DesktopPort.windows.isIgnoredWindow(w, GlobalConfig.bar.workspaces.ignoredTags)
        })
        readonly property var wsIds: WorkspaceStrip.visible(container.desktopCount, container.activeWsId, container.occupied, {
            showUnoccupied: Config.bar.workspaces.showUnoccupied,
            shown: container.shown
        })
        readonly property var pills: {
            void workspaces.count;
            return container.wsIds.map((_, i) => workspaces.itemAt(i)).filter(p => p);
        }
        property real introScale: root.animEnabled ? 0.86 : 1
        property real introOpacity: root.animEnabled ? 0 : 1

        onWsIdsChanged: root.maybeStartIntro()

        implicitWidth: isHorizontal ? (layout.implicitWidth + Tokens.padding.small) : barThickness
        implicitHeight: isHorizontal ? barThickness : (layout.implicitHeight + Tokens.padding.small)
        color: Qt.alpha(Colours.tPalette.m3surfaceContainer, Config.bar.widgetBackgroundOpacity)
        radius: Config.bar.roundedWidgets ? Tokens.rounding.small : Tokens.rounding.full
        opacity: container.introOpacity
        transform: Scale {
            origin.x: container.width / 2
            origin.y: container.height / 2
            xScale: container.introScale
            yScale: container.introScale
        }

        Item {
            anchors.fill: parent

            Loader {
                asynchronous: true
                active: Config.bar.workspaces.occupiedBg
                opacity: root.startupOverlaysVisible ? 1 : 0
                anchors.fill: layout
                sourceComponent: OccupiedBg {
                    workspaces: container.pills
                    wsSpacing: Math.floor(Tokens.spacing.small)
                    isHorizontal: container.isHorizontal
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
            Loader {
                asynchronous: true
                active: opacity > 0
                opacity: (Config.bar.workspaces.showUnoccupied || !root.startupOverlaysVisible) ? 0 : 1
                anchors.fill: layout
                sourceComponent: GapMarkers {
                    workspaces: container.pills
                    wsSpacing: Math.floor(Tokens.spacing.small)
                    isHorizontal: container.isHorizontal
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
            GridLayout {
                id: layout

                anchors.centerIn: parent
                columns: isHorizontal ? -1 : 1
                rows: isHorizontal ? 1 : -1
                flow: isHorizontal ? GridLayout.LeftToRight : GridLayout.TopToBottom
                columnSpacing: Math.floor(Tokens.spacing.small)
                rowSpacing: Math.floor(Tokens.spacing.small)

                Repeater {
                    id: workspaces

                    model: container.wsIds

                    Workspace {
                        required property int index
                        required property int modelData

                        ws: modelData
                        activeWsId: container.activeWsId
                        occupied: container.occupied
                        screenName: root.screen.name
                        animateOnLoad: root.startupAnimating
                        startReady: root.startupRevealing
                        startupIndex: index
                    }
                }
            }
            Loader {
                asynchronous: true
                anchors.horizontalCenter: isHorizontal ? undefined : parent.horizontalCenter
                anchors.verticalCenter: isHorizontal ? parent.verticalCenter : undefined
                active: Config.bar.workspaces.activeIndicator
                sourceComponent: ActiveIndicator {
                    activeWsId: container.activeWsId
                    workspaces: container.pills
                    mask: layout
                    screenName: root.screen.name
                    animateOnLoad: true
                    introShown: root.startupRevealing
                }
            }
            MouseArea {
                anchors.fill: layout
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: event => {
                    if (event.button === Qt.RightButton) {
                        const popouts = root.bar?.popouts;
                        if (!popouts)
                            return;
                        popouts.open("workspacescontext", root, "bar");
                        return;
                    }
                    const pill = container.pills.find(p => container.isHorizontal ? event.x >= p.x && event.x <= p.x + p.width : event.y >= p.y && event.y <= p.y + p.height);
                    const ws = pill?.ws;
                    if (!ws)
                        return;
                    if (container.activeWsId !== ws)
                        DesktopPort.workspaces.setDesktop(ws);
                }
                onWheel: event => {
                    if (!Config.bar.scrollActions.workspaces) return;

                    if (event.angleDelta.y > 0 || event.angleDelta.x > 0) {
                        DesktopPort.workspaces.previousDesktop();
                    } else if (event.angleDelta.y < 0 || event.angleDelta.x < 0) {
                        DesktopPort.workspaces.nextDesktop();
                    }
                }
            }
        }
    }
}
