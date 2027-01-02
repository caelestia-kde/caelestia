pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus
import "../../../services/DockWindowMenu.js" as DockWindowMenu

ColumnLayout {
    id: root

    required property PopoutState popouts
    property var model: popouts.dockModel
    readonly property string dock: DockManager.dockId(root.popouts.sourcePanel)
    property string drilledAddress: ""
    property string expandedSection: ""

    property bool isPinned: {
        if (!model)
            return false;
        return DockManager.isPinned(model.id, root.dock) || (model.entry && DockManager.isPinned(model.entry.id, root.dock));
    }

    readonly property bool isNexus: {
        if (!model)
            return false;

        const id = String(model.id ?? "").toLowerCase();
        const appClass = String(model.appClass ?? "").toLowerCase();
        const entryId = String(model.entry?.id ?? "").toLowerCase();
        if (id.includes("nexus") || appClass.includes("nexus") || entryId.includes("nexus"))
            return true;
        if (id.includes("quickshell") || appClass.includes("quickshell") || entryId.includes("quickshell"))
            return true;

        const tops = model.toplevels ?? [];
        return tops.some(t => {
            if (!t)
                return false;
            const cls = String(t.class ?? "").toLowerCase();
            if (cls.includes("quickshell") || cls.includes("nexus"))
                return true;
            const title = String(t.title ?? "");
            if (title.startsWith("Nexus") || title.toLowerCase().includes("nexus"))
                return true;
            if (PageRegistry.pages && PageRegistry.pages.some(p => p.label === title))
                return true;
            if (WindowFactory.openWindow && WindowFactory.openWindow.title === title)
                return true;
            return false;
        });
    }

    readonly property var tileWindows: {
        void DesktopPort.windows.windowList;
        return DockWindowMenu.liveWindowsOf(root.model, DesktopPort.windows.windowList);
    }
    readonly property bool groupedWindows: root.tileWindows.length > 1
    readonly property bool windowOnlyMenu: Boolean(root.popouts.selectedClientAddress)
    readonly property string activeWindowAddress: root.popouts.selectedClientAddress || root.drilledAddress
    readonly property var activeWindow: {
        void DesktopPort.windows.windowList;
        if (!root.activeWindowAddress)
            return root.groupedWindows ? null : DockWindowMenu.preferredWindow(root.model, "", DesktopPort.windows.windowList);
        return DockWindowMenu.liveWindow(root.model, root.activeWindowAddress, DesktopPort.windows.windowList);
    }
    readonly property bool showingWindowActions: Boolean(root.activeWindow && root.activeWindow.address)
    readonly property bool showingWindowList: root.groupedWindows && !root.showingWindowActions && !root.windowOnlyMenu
    readonly property var desktopChoices: {
        void DesktopPort.workspaces.list;
        return DockWindowMenu.desktopEntries(DesktopPort.workspaces.list || [], root.activeWindow);
    }
    readonly property var screenChoices: {
        void DesktopPort.monitors.list;
        return DockWindowMenu.screenEntries(DesktopPort.monitors.list || [], root.activeWindow);
    }
    readonly property bool canMoveToScreen: root.screenChoices.length > 1

    property real scaleOffset: 1.0
    property real fontScale: 1.0
    property bool _isSidebarOpen: false
    readonly property real minWidth: 200 * root.scaleOffset
    readonly property real maxWidth: 480 * root.scaleOffset
    readonly property real metricsWidth: Math.max(metrics.advanceWidth(qsTr("Pin to dock")), metrics.advanceWidth(qsTr("Unpin from dock")), metrics.advanceWidth(qsTr("Show all windows")), metrics.advanceWidth(qsTr("Open new window")), metrics.advanceWidth(qsTr("End task")) + 36 * root.scaleOffset, metrics.advanceWidth(qsTr("Move")), metrics.advanceWidth(qsTr("Resize")), metrics.advanceWidth(qsTr("Minimize")), metrics.advanceWidth(qsTr("Restore")), metrics.advanceWidth(qsTr("Maximize")), metrics.advanceWidth(qsTr("Keep above")), metrics.advanceWidth(qsTr("Stop keeping above")), metrics.advanceWidth(qsTr("Fullscreen")), metrics.advanceWidth(qsTr("Leave fullscreen")), metrics.advanceWidth(qsTr("Move to desktop")), metrics.advanceWidth(qsTr("Move to screen")), metrics.advanceWidth(qsTr("All desktops")), metrics.advanceWidth(qsTr("Close")), metrics.advanceWidth(qsTr("Close all")), metrics.advanceWidth(qsTr("Back")))
    readonly property real recentMetricsWidth: {
        let widest = metrics.advanceWidth(qsTr("Recent files"));
        for (const entry of Recents.entries)
            widest = Math.max(widest, metrics.advanceWidth(entry.name ?? ""));
        return widest;
    }
    readonly property real windowMetricsWidth: {
        let widest = 0;
        for (const win of root.tileWindows)
            widest = Math.max(widest, metrics.advanceWidth(DockWindowMenu.windowTitle(win, "")));
        return widest;
    }
    readonly property real contentWidth: Math.max(root.metricsWidth, root.recentMetricsWidth, root.windowMetricsWidth) + Tokens.padding.medium * 4 * root.scaleOffset

    readonly property var appNames: [model?.id, model?.appClass, model?.entry?.id].filter(name => typeof name === "string" && name.length > 0)

    readonly property bool hasWindows: {
        void DesktopPort.workspaces.list;
        const wins = DesktopPort.windows.filterWindows(DesktopPort.windows.windowList || [], DesktopPort.workspaces.activeId, "", true);
        return wins.some(w => DesktopPort.windows.windowMatchesApp(w, root.appNames));
    }

    function loadRecents(): void {
        Recents.load(root.appNames);
    }

    function openRecent(entry: var): void {
        Launch.exec(["xdg-open", entry.path]);
        root.closeMenu();
    }

    function closeMenu(): void {
        root.popouts.selectedClientAddress = "";
        root.popouts.hasCurrent = false;
    }

    function workspaceLabel(choice: var): string {
        if (!choice)
            return "";
        if (choice.id === -2)
            return qsTr("All desktops");
        if (choice.name && isNaN(choice.name))
            return choice.name;
        return qsTr("Workspace %1").arg(choice.id);
    }

    function toggleSection(name: string): void {
        root.expandedSection = root.expandedSection === name ? "" : name;
    }

    function startInteractive(win: var, resize: bool): void {
        if (!win || !win.address)
            return;
        const address = String(win.address);
        // Close first so the overlay drops its full-screen input mask. The
        // port then restores, activates, and waits for the close fade
        // before asking KWin to take the pointer.
        root.closeMenu();
        if (resize)
            DesktopPort.windows.requestResize(address);
        else
            DesktopPort.windows.requestMove(address);
    }

    function minimizeOrRestore(win: var): void {
        if (!win || !win.address)
            return;
        if (win.minimized)
            DesktopPort.windows.focusWindow(String(win.address));
        else
            DesktopPort.windows.minimizeWindow(String(win.address));
        root.closeMenu();
    }

    function maximizeOrRestore(win: var): void {
        if (!win || !win.address)
            return;
        DesktopPort.windows.setMaximized(String(win.address), !win.maximized);
        root.closeMenu();
    }

    function toggleKeepAbove(win: var): void {
        if (!win || !win.address)
            return;
        DesktopPort.windows.setWindowProperty(String(win.address), "keep_above", !win.keepAbove);
        root.closeMenu();
    }

    function toggleFullscreen(win: var): void {
        if (!win || !win.address)
            return;
        DesktopPort.windows.setFullscreen(String(win.address), !win.fullscreen);
        root.closeMenu();
    }

    function moveToDesktop(win: var, desktopId: int): void {
        if (!win || !win.address)
            return;
        DesktopPort.windows.setWindowDesktop(String(win.address), desktopId);
        root.closeMenu();
    }

    function moveToScreen(win: var, outputName: string): void {
        if (!win || !win.address || !outputName)
            return;
        DesktopPort.windows.sendToOutput(String(win.address), outputName);
        root.closeMenu();
    }

    function closeWindow(win: var): void {
        if (!win || !win.address)
            return;
        DesktopPort.windows.closeWindow(String(win.address));
        root.closeMenu();
    }

    function closeAllWindows(): void {
        for (const win of root.tileWindows)
            DesktopPort.windows.closeWindow(String(win.address));
        root.closeMenu();
    }

    onAppNamesChanged: root.loadRecents()
    onModelChanged: {
        if (root.drilledAddress && !DockWindowMenu.windowByAddress(root.tileWindows, root.drilledAddress))
            root.drilledAddress = "";
        root.expandedSection = "";
    }
    onTileWindowsChanged: {
        if (root.drilledAddress && !DockWindowMenu.windowByAddress(root.tileWindows, root.drilledAddress))
            root.drilledAddress = "";
    }
    onActiveWindowChanged: {
        if (root.windowOnlyMenu && !root.activeWindow)
            root.closeMenu();
    }
    Component.onCompleted: root.loadRecents()

    width: Math.min(root.maxWidth, Math.max(root.minWidth, root.contentWidth))
    spacing: Tokens.spacing.medium * scaleOffset

    Connections {
        function onSelectedClientAddressChanged(): void {
            root.drilledAddress = "";
            root.expandedSection = "";
        }

        function onCurrentNameChanged(): void {
            if (root.popouts.currentName !== "dockcontext") {
                root.drilledAddress = "";
                root.expandedSection = "";
                root.popouts.selectedClientAddress = "";
            }
        }

        target: root.popouts
    }

    StyledRect {
        Layout.fillWidth: true
        implicitHeight: cardLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: true
        visible: !root.windowOnlyMenu && model && model.entry != null

        ColumnLayout {
            id: cardLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.small * root.scaleOffset

            DockAction {
                label: root.isPinned ? qsTr("Unpin from dock") : qsTr("Pin to dock")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: {
                    const idToPin = model.entry ? model.entry.id : model.id;

                    if (root.isPinned) {
                        DockManager.unpinApp(model.id, root.dock);
                        if (idToPin !== model.id)
                            DockManager.unpinApp(idToPin, root.dock);
                    } else {
                        DockManager.pinApp(idToPin, root.dock);
                    }

                    root.closeMenu();
                }
            }

            DockAction {
                visible: root.hasWindows
                label: qsTr("Show all windows")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: {
                    Visibilities.showAppWindows(root.appNames);
                    root.closeMenu();
                }
            }

            DockAction {
                label: qsTr("Open new window")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: {
                    if (model.entry)
                        Launch.launchEntry(model.entry);

                    root.closeMenu();
                }
            }
        }
    }

    StyledRect {
        Layout.fillWidth: true
        visible: root.showingWindowList || root.showingWindowActions
        implicitHeight: windowLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: true

        ColumnLayout {
            id: windowLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.small * root.scaleOffset

            DockAction {
                visible: root.drilledAddress.length > 0 && !root.windowOnlyMenu
                label: qsTr("Back")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: {
                    root.drilledAddress = "";
                    root.expandedSection = "";
                }
            }

            StyledText {
                visible: root.showingWindowActions
                Layout.fillWidth: true
                text: DockWindowMenu.windowTitle(root.activeWindow, model?.entry?.name || model?.appClass || "")
                color: Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
                font.pointSize: Tokens.font.body.small.pointSize * root.fontScale
            }

            Repeater {
                model: root.showingWindowList ? root.tileWindows : []

                delegate: DockAction {
                    required property var modelData

                    label: DockWindowMenu.windowTitle(modelData, qsTr("Window"))
                    scaleOffset: root.scaleOffset
                    fontScale: root.fontScale
                    expandable: true

                    onActivated: {
                        root.drilledAddress = String(modelData.address);
                        root.expandedSection = "";
                    }
                }
            }

            DockAction {
                visible: root.showingWindowList && !root.isNexus
                label: qsTr("Close all")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.closeAllWindows()
            }

            DockAction {
                visible: root.showingWindowActions
                label: qsTr("Move")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.startInteractive(root.activeWindow, false)
            }

            DockAction {
                visible: root.showingWindowActions
                label: qsTr("Resize")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.startInteractive(root.activeWindow, true)
            }

            DockAction {
                visible: root.showingWindowActions
                label: root.activeWindow?.minimized ? qsTr("Restore") : qsTr("Minimize")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.minimizeOrRestore(root.activeWindow)
            }

            DockAction {
                visible: root.showingWindowActions
                label: root.activeWindow?.maximized ? qsTr("Restore") : qsTr("Maximize")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.maximizeOrRestore(root.activeWindow)
            }

            DockAction {
                visible: root.showingWindowActions
                label: root.activeWindow?.keepAbove ? qsTr("Stop keeping above") : qsTr("Keep above")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.toggleKeepAbove(root.activeWindow)
            }

            DockAction {
                visible: root.showingWindowActions
                label: root.activeWindow?.fullscreen ? qsTr("Leave fullscreen") : qsTr("Fullscreen")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.toggleFullscreen(root.activeWindow)
            }

            DockAction {
                visible: root.showingWindowActions && root.desktopChoices.length > 0
                label: qsTr("Move to desktop")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale
                expandable: true
                expanded: root.expandedSection === "desktop"

                onActivated: root.toggleSection("desktop")
            }

            Repeater {
                model: root.showingWindowActions && root.expandedSection === "desktop" ? root.desktopChoices : []

                delegate: DockAction {
                    required property var modelData

                    label: root.workspaceLabel(modelData)
                    scaleOffset: root.scaleOffset
                    fontScale: root.fontScale
                    indented: true
                    actionEnabled: !modelData.current

                    onActivated: root.moveToDesktop(root.activeWindow, modelData.id)
                }
            }

            DockAction {
                visible: root.showingWindowActions && root.canMoveToScreen
                label: qsTr("Move to screen")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale
                expandable: true
                expanded: root.expandedSection === "screen"

                onActivated: root.toggleSection("screen")
            }

            Repeater {
                model: root.showingWindowActions && root.expandedSection === "screen" ? root.screenChoices : []

                delegate: DockAction {
                    required property var modelData

                    label: modelData.name
                    scaleOffset: root.scaleOffset
                    fontScale: root.fontScale
                    indented: true
                    actionEnabled: !modelData.current

                    onActivated: root.moveToScreen(root.activeWindow, modelData.name)
                }
            }

            DockAction {
                visible: root.showingWindowActions && !root.isNexus
                label: qsTr("Close")
                scaleOffset: root.scaleOffset
                fontScale: root.fontScale

                onActivated: root.closeWindow(root.activeWindow)
            }
        }
    }

    StyledRect {
        Layout.fillWidth: true
        visible: !root.windowOnlyMenu && Recents.entries.length > 0
        implicitHeight: recentLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
        radius: Tokens.rounding.medium * root.scaleOffset
        color: Colours.tPalette.m3surfaceContainer
        clip: true

        ColumnLayout {
            id: recentLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.medium * root.scaleOffset
            spacing: Tokens.spacing.extraSmall

            StyledText {
                Layout.fillWidth: true
                text: qsTr("Recent files")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            Repeater {
                model: ScriptModel {
                    values: [...Recents.entries]
                }

                delegate: StyledRect {
                    id: recentRow

                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: recentLabel.implicitHeight + Tokens.padding.small * root.scaleOffset
                    radius: Tokens.rounding.full
                    color: "transparent"

                    StateLayer {
                        anchors.fill: parent
                        radius: recentRow.radius
                        onClicked: root.openRecent(recentRow.modelData)
                    }

                    StyledText {
                        id: recentLabel

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: recentRow.modelData.name
                        elide: Text.ElideMiddle
                        font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
                    }
                }
            }
        }
    }

    IconTextButton {
        Layout.fillWidth: true
        inactiveColour: Colours.palette.m3primaryContainer
        inactiveOnColour: Colours.palette.m3onPrimaryContainer
        verticalPadding: Tokens.padding.small * root.scaleOffset
        text: qsTr("End task")
        icon: "close"
        visible: {
            if (root.windowOnlyMenu)
                return false;
            if (!model || !model.toplevels || model.toplevels.length === 0) return false;
            return !root.isNexus;
        }
        onClicked: {
            for (const toplevel of model.toplevels) {
                if (toplevel.pid) {
                    Quickshell.execDetached(["kill", "-15", String(toplevel.pid)]);
                } else {
                    DesktopPort.windows.closeWindow(String(toplevel.address));
                }
            }
            root.closeMenu();
        }
    }

    FontMetrics {
        id: metrics

        font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
    }

    component DockAction: StyledRect {
        id: action

        required property string label
        property real scaleOffset: 1
        property real fontScale: 1
        property bool expandable: false
        property bool expanded: false
        property bool indented: false
        property bool actionEnabled: true

        signal activated

        Layout.fillWidth: true
        implicitHeight: actionLabel.implicitHeight
        radius: Tokens.rounding.full
        color: "transparent"
        opacity: action.actionEnabled ? 1 : 0.45

        StateLayer {
            anchors.margins: -Tokens.padding.medium / 2 * action.scaleOffset
            anchors.leftMargin: -Tokens.padding.medium * action.scaleOffset
            anchors.rightMargin: -Tokens.padding.medium * action.scaleOffset

            radius: action.radius
            disabled: !action.actionEnabled

            onClicked: action.activated()
        }

        StyledText {
            id: actionLabel

            anchors.left: parent.left
            anchors.right: actionIcon.left
            anchors.leftMargin: action.indented ? Tokens.padding.medium * action.scaleOffset : 0
            anchors.rightMargin: action.expandable ? Tokens.spacing.small * action.scaleOffset : 0
            text: action.label
            elide: Text.ElideRight
            font.pointSize: Tokens.font.body.medium.pointSize * action.fontScale
        }

        MaterialIcon {
            id: actionIcon

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: action.expandable
            text: action.expanded ? "expand_more" : "chevron_right"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle.pointSize: Tokens.font.body.medium.pointSize * action.fontScale
        }
    }
}
