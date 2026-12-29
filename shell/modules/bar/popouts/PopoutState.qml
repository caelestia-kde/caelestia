import QtQuick
import Caelestia.Port
import qs.services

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
                root.hasCurrent = false;
        }

        target: DesktopPort.windows
    }

    signal detachRequested(mode: string)

    function is(name: string): bool {
        return root.hasCurrent && root.currentName === name;
    }

    // Where an anchor sits along the bar: the centre of the item that opened the popout.
    function centerOf(anchor: var): real {
        return root.isHorizontal
            ? anchor.mapToItem(null, anchor.width / 2, 0).x
            : (anchor.mapToItem(null, 0, anchor.height / 2).y ?? 0);
    }

    // The one way to open a popout. The order matters: assigning the name first lets
    // onCurrentNameChanged clear a stale pin before the new one is set, and the popout is
    // announced last so its size and anchor are already in place.
    function open(name: string, anchor: var, pinned = false): void {
        const reopening = root.is(name);
        root.currentName = name;
        root.currentCenter = root.centerOf(anchor);
        // A hover that keeps reporting the popout it already opened must not undo the
        // pin a click gave it.
        if (!reopening || pinned)
            root.staysOpen = pinned;
        root.hasCurrent = true;
    }

    // For an anchor that is a point rather than an item: a pointer, or the middle of the
    // screen. Like centerOf, it is the axis the bar runs along that the popout follows.
    function openAt(name: string, point: var, pinned = false): void {
        const reopening = root.is(name);
        root.currentName = name;
        root.currentCenter = root.isHorizontal ? point.x : point.y;
        if (!reopening || pinned)
            root.staysOpen = pinned;
        root.hasCurrent = true;
    }

    function toggle(name: string, anchor: var, pinned = false): void {
        if (root.is(name)) {
            root.close();
            return;
        }
        root.open(name, anchor, pinned);
    }

    // Pages the open popout to another name, keeping its anchor.
    function show(name: string): void {
        root.currentName = name;
    }

    function close(): void {
        root.hasCurrent = false;
    }

    function recenter(anchor: var): void {
        if (root.hasCurrent)
            root.currentCenter = root.centerOf(anchor);
    }

    onHasCurrentChanged: {
        if (hasCurrent)
            Visibilities.closeTransients("popouts");
        if (!hasCurrent)
            root.staysOpen = false;
    }
    onCurrentNameChanged: root.staysOpen = false
}
