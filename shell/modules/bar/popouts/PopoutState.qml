import QtQuick
import Caelestia.Port
import qs.services
import "Popouts.js" as Kinds

QtObject {
    id: root

    property string currentName
    property bool hasCurrent
    property string sourcePanel: ""
    // Where the open popout is centred along the bar. It lives with the state rather than
    // on the bar's wrapper because the tray's box hands its icons this object, and an icon
    // opens its menu through the same path the bar's own icons use.
    property real currentCenter
    property bool staysOpen: false
    // The launcher owns hover while it is open: the pointer crossing the bar on
    // its way to a tray icon must not open a preview under it, and the bar must
    // not close what the launcher's own dismissal owns.
    readonly property bool hoverSuppressed: Visibilities.launcherOpen
    property var dockModel: null
    property var tasksModel: null
    property string selectedClientAddress: ""
    property bool sidebarOpen: false
    property bool isHorizontal: true
    // A popout the user opened — a click, not a hover preview — so it stays until dismissed.
    readonly property bool isPinned: hasCurrent && staysOpen

    property Connections _focusWatch: Connections {
        function onActiveWindowChanged(): void {
            if (root.isPinned && DesktopPort.windows.activeWindow?.class)
                root.close();
        }

        target: DesktopPort.windows
    }

    signal detachRequested(mode: string)

    function is(name: string): bool {
        return Kinds.isOpen(root._state(), name);
    }

    // The state the machine in Popouts.js works on.
    function _state(): var {
        return {
            hasCurrent: root.hasCurrent,
            currentName: root.currentName,
            pinned: root.staysOpen
        };
    }

    // Stores what a transition returned. The name goes first and the open flag last, so a
    // listener of hasCurrent sees the popout fully set up.
    function _apply(next: var): void {
        root.currentName = next.currentName;
        root.staysOpen = next.pinned;
        root.hasCurrent = next.hasCurrent;
    }

    // Where an anchor sits along the bar: the centre of the laid-out item that opened the
    // popout.
    function centerOf(anchor: var): real {
        return root.isHorizontal
            ? anchor.mapToItem(null, anchor.width / 2, 0).x
            : (anchor.mapToItem(null, 0, anchor.height / 2).y ?? 0);
    }

    // The one way to open a popout, from the panel (`bar` or `dockPanel`) the anchor lives
    // on. The panel is recorded first because it decides which axis the popout is centred on.
    function open(name: string, anchor: var, panel = "", pinned = false): void {
        root.sourcePanel = panel;
        root.currentCenter = root.centerOf(anchor);
        root._apply(Kinds.open(root._state(), name, pinned));
    }

    // For an anchor that is a point rather than an item: a pointer, or the middle of the
    // screen. Like centerOf, it is the axis the bar runs along that the popout follows.
    function openAt(name: string, point: var, panel = "", pinned = false): void {
        root.sourcePanel = panel;
        root.currentCenter = root.isHorizontal ? point.x : point.y;
        root._apply(Kinds.open(root._state(), name, pinned));
    }

    function toggle(name: string, anchor: var, panel = "", pinned = false): void {
        if (root.is(name)) {
            root.close();
            return;
        }
        root.open(name, anchor, panel, pinned);
    }

    // Pages the open popout to another name, keeping its anchor. Like any name change it
    // gives up the pin.
    function show(name: string): void {
        root._apply(Kinds.show(root._state(), name));
    }

    function close(): void {
        root._apply(Kinds.close(root._state()));
    }

    function recenter(anchor: var): void {
        if (root.hasCurrent)
            root.currentCenter = root.centerOf(anchor);
    }

    onHasCurrentChanged: {
        if (hasCurrent)
            Visibilities.closeTransients("popouts");
    }
}
