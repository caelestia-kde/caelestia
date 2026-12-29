pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus
import qs.modules.windowinfo
import "Popouts.js" as Kinds

Item {
    id: root

    required property ShellScreen screen
    required property real offsetScale
    required property DrawerVisibilities visibilities
    Config.screen: root.screen.name
    readonly property alias content: content
    readonly property alias winfo: winfo
    readonly property real nonAnimWidth: content.shouldBeActive ? content.implicitWidth : winfo.shouldBeActive ? winfo.implicitWidth : content.implicitWidth
    readonly property real nonAnimHeight: content.shouldBeActive ? content.implicitHeight : winfo.shouldBeActive ? winfo.implicitHeight : content.implicitHeight
    readonly property Item current: (content.item as Content)?.current ?? null
    readonly property bool isDetached: detachedMode.length > 0
    readonly property bool sidebarOpen: popoutState.sidebarOpen
    readonly property bool currentIsContext: (content.item as Content)?.currentIsContext ?? false
    readonly property bool currentOwnsSurface: (content.item as Content)?.currentOwnsSurface ?? false
    readonly property real currentMargin: (content.item as Content)?.popoutMargin ?? Tokens.padding.large
    readonly property bool blocksHoverNames: hasCurrent && !currentOwnsSurface && !popoutState.is("trayOverflow")
    readonly property bool isContextPopout: hasCurrent && currentIsContext
    // hover previews and context menus are transient, so shoving panels around for
    // them feels jittery. The clock popout is deliberately NOT here — the calendar
    // is a real panel-sized popout and displaces notifications like audio/network do.
    readonly property bool isDockPopout: Kinds.isDockHugging(currentName) || currentIsContext
    // Every field the protocol writes stays read-only here, so the only way to change the
    // open popout is through the calls below.
    readonly property alias currentName: popoutState.currentName
    readonly property alias hasCurrent: popoutState.hasCurrent
    readonly property alias isPinned: popoutState.isPinned
    readonly property alias hoverSuppressed: popoutState.hoverSuppressed
    readonly property alias sourcePanel: popoutState.sourcePanel
    property alias dockModel: popoutState.dockModel
    property alias tasksModel: popoutState.tasksModel
    property alias selectedClientAddress: popoutState.selectedClientAddress
    readonly property alias currentCenter: popoutState.currentCenter
    property bool isPanelHorizontal: true
    // Like isDockPopout this outlives `hasCurrent`: the fade-out still reads the popout it is
    // closing. isDockMenu is guarded instead, so a context menu stops counting as one once it
    // has closed.
    readonly property bool isDockPanelPopout: sourcePanel === "dockPanel" || (sourcePanel === "" && Kinds.isOverDockPanel(currentName))
    readonly property bool isDockMenu: hasCurrent && Kinds.isDockMenu(currentName)
    property bool underSidebar: true
    property string detachedMode
    readonly property QtObject dummy: QtObject {}
    property int animLength: dummy.Tokens.anim.durations.expressiveDefaultSpatial
    property var animCurve: dummy.Tokens.anim.expressiveDefaultSpatial

    function setAnims(detach: bool): void {
        const type = `expressive${detach ? "Slow" : "Default"}Spatial`;
        animLength = dummy.Tokens.anim.durations[type];
        animCurve = dummy.Tokens.anim[type];
    }
    function detach(mode: string): void {
        setAnims(true);
        if (mode === "winfo") {
            detachedMode = mode;
            focus = true;
        } else {
            WindowFactory.create(null, {
                initialPageIdx: mode,
                initialSubPage: PageRegistry.defaultSubPageForKey(mode)
            });
            close();
        }
        setAnims(false);
    }
    function open(name: string, anchor: var, panel = "", pinned = false): void {
        popoutState.open(name, anchor, panel, pinned);
    }
    function openAt(name: string, point: var, panel = "", pinned = false): void {
        popoutState.openAt(name, point, panel, pinned);
    }
    function toggle(name: string, anchor: var, panel = "", pinned = false): void {
        popoutState.toggle(name, anchor, panel, pinned);
    }
    function show(name: string): void {
        popoutState.show(name);
    }
    function recenter(anchor: var): void {
        popoutState.recenter(anchor);
    }
    function is(name: string): bool {
        return popoutState.is(name);
    }
    function close(): void {
        popoutState.close();
        detachedMode = "";
    }
    // The close animation has finished, so which panel opened the popout no longer matters.
    function forgetPanel(): void {
        popoutState.sourcePanel = "";
    }

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight
    focus: hasCurrent
    Keys.onEscapePressed: {
        if (popoutState.is("wirelesspassword") && content.item) {
            const passwordPopout = (content.item as Content)?.children.find(c => c.name === "wirelesspassword");
            if (passwordPopout && passwordPopout.item) {
                passwordPopout.item.closeDialog();
                return;
            }
        }
        close();
    }
    Keys.onPressed: event => {
        if (popoutState.is("wirelesspassword")) {
            event.accepted = false;
        }
    }

    PopoutState {
        id: popoutState

        // Only attach to the sidebar when the popout would open below it anyway;
        // otherwise it would end up away from the item that opened it.
        sidebarOpen: root.visibilities.sidebar && root.underSidebar
        isHorizontal: root.isPanelHorizontal
        onDetachRequested: mode => root.detach(mode)
    }
    Binding {
        when: root.isDetached || popoutState.is("wirelesspassword") || (popoutState.is("clock") && Countdowns.composing)

        target: QsWindow.window
        property: "WlrLayershell.keyboardFocus"
        value: WlrKeyboardFocus.OnDemand
    }
    Comp {
        id: content

        shouldBeActive: root.hasCurrent && !root.detachedMode
        anchors.fill: parent
        sourceComponent: Content {
            popouts: popoutState
            visibilities: root.visibilities
        }
    }
    Comp {
        id: winfo

        shouldBeActive: root.detachedMode === "winfo"
        anchors.centerIn: parent
        sourceComponent: WindowInfo {
            clientAddress: popoutState.selectedClientAddress
        }
        onShouldBeActiveChanged: {
            if (!shouldBeActive) {
                popoutState.selectedClientAddress = "";
            }
        }
    }
    Behavior on implicitWidth {
        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }
    Behavior on implicitHeight {
        enabled: root.offsetScale < 1

        Anim {
            duration: root.animLength
            easing: root.animCurve
        }
    }

    component Comp: Loader {
        id: comp

        property bool shouldBeActive

        active: false
        opacity: 0
        states: State {
            name: "active"
            when: comp.shouldBeActive

            PropertyChanges {
                comp.opacity: 1
                comp.active: true
            }
        }
        transitions: [
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        type: Anim.DefaultEffects
                        property: "opacity"
                    }
                }
            },
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        type: Anim.FastEffects
                        property: "opacity"
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            }
        ]
    }
}
