pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia
import Caelestia.Config
import Caelestia.Port
import qs.services

Singleton {
    id: root

    readonly property var activeWindow: DesktopPort.windows.activeWindow
    readonly property var lastActiveWindow: DesktopPort.windows.lastActiveWindow
    readonly property var windowList: DesktopPort.windows.windowList
    readonly property string activeOutputName: DesktopPort.monitors.activeOutputName
    readonly property string pendingFocusAddress: DesktopPort.windows.pendingFocusAddress
    readonly property string highlightedAddress: DesktopPort.windows.highlightedAddress
    readonly property var workspaces: DesktopPort.workspaces.list || []
    readonly property int activeWsId: DesktopPort.workspaces.activeId
    readonly property var activeByOutput: DesktopPort.workspaces.activeByOutput || ({})
    readonly property real swipeOffset: DesktopPort.workspaces.swipeOffset
    readonly property var swipeOffsetByOutput: DesktopPort.workspaces.swipeOffsetByOutput || ({})
    readonly property bool showingDesktop: DesktopPort.workspaces.showingDesktop
    readonly property var toplevels: ({ values: root.windowList })
    readonly property var activeToplevel: root.activeWindow
    readonly property var focusedWorkspace: ({ id: root.activeWsId, name: root.activeWsId.toString() })
    readonly property bool capsLock: DesktopPort.keyboard.capsLock
    readonly property bool numLock: DesktopPort.keyboard.numLock
    readonly property string defaultKbLayout: ""
    readonly property string kbLayoutFull: DesktopPort.keyboard.activeLabel
    readonly property string kbLayout: DesktopPort.keyboard.activeShortLabel
    readonly property string screenNames: Quickshell.screens.map(s => s.name).join(",")
    property bool hadKeyboard: false
    readonly property var monitors: DesktopPort.monitors.list
    readonly property var focusedMonitor: DesktopPort.monitors.focused

    signal configReloaded

    function focusedOutputName(): string {
        void root.activeOutputName;
        void root.monitors;
        return DesktopPort.monitors.focusedOutputName();
    }

    function hasScreen(name: string): bool {
        void DesktopPort.monitors.list;
        return DesktopPort.monitors.hasScreen(name ?? "");
    }

    function screenForName(name: string): ShellScreen {
        if (!name)
            return null;
        return Quickshell.screens.find(s => s.name === name) ?? null;
    }

    function fallbackOutputName(): string {
        return DesktopPort.monitors.focusedOutputName();
    }

    function focusWindow(address: string): void {
        DesktopPort.windows.focusWindow(address ?? "");
    }

    function closeWindow(address: string): void {
        DesktopPort.windows.closeWindow(address ?? "");
    }

    function minimizeWindow(address: string): void {
        DesktopPort.windows.minimizeWindow(address ?? "");
    }

    function maximizeWindow(address: string, horz: bool, vert: bool): void {
        DesktopPort.windows.maximizeWindow(address ?? "", horz ?? true, vert ?? true);
    }

    function raiseWindow(address: string): void {
        DesktopPort.windows.raiseWindow(address ?? "");
    }

    function showAppMenu(service: string, objectPath: string, x: int, y: int, actionId: int): void {
        DesktopPort.windows.showAppMenu(service ?? "", objectPath ?? "", x ?? 0, y ?? 0, actionId ?? 0);
    }

    function setWindowDesktop(address: string, desktopId: int): void {
        DesktopPort.windows.setWindowDesktop(address ?? "", desktopId);
    }

    function sendToOutput(address: string, outputName: string): void {
        DesktopPort.windows.sendToOutput(address ?? "", outputName ?? "");
    }

    function setFullscreen(address: string, fullscreen: bool): void {
        DesktopPort.windows.setFullscreen(address ?? "", fullscreen);
    }

    function setMaximized(address: string, maximized: bool): void {
        DesktopPort.windows.setMaximized(address ?? "", maximized);
    }

    function requestMove(address: string): void {
        DesktopPort.windows.requestMove(address ?? "");
    }

    function requestResize(address: string): void {
        DesktopPort.windows.requestResize(address ?? "");
    }

    function highlightWindow(address: string): void {
        DesktopPort.windows.highlightWindow(address ?? "");
    }

    function clearHighlight(): void {
        DesktopPort.windows.clearHighlight();
    }

    function windowsForWorkspace(workspace: var, includeAll: bool): var {
        void root.windowList;
        void root.workspaces;
        return DesktopPort.windows.windowsForWorkspace(workspace, includeAll ?? true);
    }

    function openedApp(screenName: string): var {
        void root.activeWindow;
        void root.lastActiveWindow;
        void root.windowList;
        void root.workspaces;
        void root.activeWsId;
        void root.activeByOutput;
        void root.showingDesktop;
        return DesktopPort.windows.openedApp(screenName ?? "");
    }

    function activeWorkspaceFor(screenName: string): int {
        void root.activeWsId;
        void root.activeByOutput;
        return DesktopPort.workspaces.activeWorkspaceFor(screenName ?? "");
    }

    function activeWorkspaceUuidFor(screenName: string): string {
        void root.activeWsId;
        void root.activeByOutput;
        void root.workspaces;
        return DesktopPort.workspaces.activeWorkspaceUuidFor(screenName ?? "");
    }

    function workspaceOnOtherScreen(wsId: int, screenName: string): bool {
        void root.activeByOutput;
        return DesktopPort.workspaces.workspaceOnOtherScreen(wsId, screenName ?? "");
    }

    function isWindowOnWorkspace(win: var, wsTarget: var, includeAll: bool): bool {
        return DesktopPort.windows.isWindowOnWorkspace(win, wsTarget, includeAll ?? true);
    }

    function filterWindows(list: var, wsTarget: var, screenName: string, includeAllWorkspaces: bool): var {
        void root.windowList;
        void root.monitors;
        void root.workspaces;
        return DesktopPort.windows.filterWindows(list, wsTarget, screenName ?? "", includeAllWorkspaces ?? true);
    }

    function classNamesApp(cls: string, names: var): bool {
        return DesktopPort.windows.classNamesApp(cls ?? "", names);
    }

    function windowMatchesApp(w: var, names: var): bool {
        return DesktopPort.windows.windowMatchesApp(w, names);
    }

    function cursorOutputName(): string {
        return DesktopPort.monitors.cursorOutputName();
    }

    function refreshWindows(): void {
        DesktopPort.windows.refreshWindows();
    }

    function setActiveOutputName(outputName: string): void {
        DesktopPort.monitors.setActiveOutputName(outputName ?? "");
    }

    function switchToWorkspace(wsId: var, screenName: string): void {
        DesktopPort.workspaces.switchTo(String(wsId ?? ""), screenName ?? "");
    }

    function createWorkspace(name: string): void {
        DesktopPort.workspaces.createWorkspace(name ?? "");
    }

    function removeWorkspace(id: string): void {
        DesktopPort.workspaces.removeWorkspace(id ?? "");
    }

    function indexForId(id: string): int {
        void root.workspaces;
        return DesktopPort.workspaces.indexForId(id ?? "");
    }

    function uuidForIndex(index: int): string {
        void root.workspaces;
        return DesktopPort.workspaces.uuidForIndex(index);
    }

    function setDesktop(index: int): void {
        DesktopPort.workspaces.setDesktop(index);
    }

    function nextDesktop(): void {
        DesktopPort.workspaces.nextDesktop();
    }

    function previousDesktop(): void {
        DesktopPort.workspaces.previousDesktop();
    }

    function setShowingDesktop(showing: bool): void {
        DesktopPort.workspaces.setShowingDesktop(showing);
    }

    function isXwaylandVideoBridge(win: var): bool {
        return DesktopPort.windows.isXwaylandVideoBridge(win);
    }

    function isIgnoredWindow(win: var): bool {
        return DesktopPort.windows.isIgnoredWindow(win, GlobalConfig.bar.workspaces.ignoredTags);
    }

    function hasFullscreen(): bool {
        return DesktopPort.monitors.hasFullscreen;
    }

    function hasFullscreenOn(screenName: string): bool {
        void DesktopPort.monitors.fullscreenOutputs;
        return DesktopPort.monitors.hasFullscreenOn(screenName ?? "");
    }

    function hasWindowOverlapping(screenName: string, x: real, y: real, width: real, height: real, focusedOnly: bool): bool {
        void root.windowList;
        void root.activeWindow;
        void root.workspaces;
        void root.activeWsId;
        void root.activeByOutput;
        return DesktopPort.windows.hasWindowOverlapping(screenName ?? "", x, y, width, height, focusedOnly);
    }

    function windowHidesDesktopWidgets(screenName: string, hideOnAll: bool): bool {
        void root.windowList;
        void root.workspaces;
        void root.activeWsId;
        void root.activeByOutput;
        return DesktopPort.windows.windowHidesDesktopWidgets(screenName ?? "", hideOnAll);
    }

    function monitorNames(): list<string> {
        return DesktopPort.monitors.list.map(m => m.name);
    }

    function monitorFor(screen: ShellScreen): var {
        void root.monitors;
        if (!screen)
            return null;
        const monitor = DesktopPort.monitors.forScreen(screen.name);
        return monitor && monitor.name ? monitor : null;
    }

    function getFocusedMonitor(): string {
        const m = root.focusedMonitor;
        if (!m || !m.name)
            return "null";
        return JSON.stringify({ id: m.id, name: m.name, focused: m.focused, activeWorkspace: m.activeWorkspace }, null, 2);
    }

    function listMonitors(): string {
        return root.monitorNames().join(", ");
    }

    onCapsLockChanged: {
        if (!GlobalConfig.utilities.toasts.capsLockChanged)
            return;
        Toaster.toast(
            capsLock ? qsTr("Caps lock enabled") : qsTr("Caps lock disabled"),
            capsLock ? qsTr("Caps lock is currently enabled") : qsTr("Caps lock is currently disabled"),
            capsLock ? "keyboard_capslock_badge" : "keyboard_capslock"
        );
    }

    onNumLockChanged: {
        if (!GlobalConfig.utilities.toasts.numLockChanged)
            return;
        Toaster.toast(
            numLock ? qsTr("Num lock enabled") : qsTr("Num lock disabled"),
            numLock ? qsTr("Num lock is currently enabled") : qsTr("Num lock is currently disabled"),
            numLock ? "looks_one" : "timer_1"
        );
    }

    onKbLayoutFullChanged: {
        if (hadKeyboard && GlobalConfig.utilities.toasts.kbLayoutChanged)
            Toaster.toast(qsTr("Keyboard layout changed"), qsTr("Layout changed to: %1").arg(kbLayoutFull), "keyboard");
        hadKeyboard = kbLayoutFull.length > 0;
    }

    IpcHandler {
        function getFocusedMonitor(): string {
            return root.getFocusedMonitor();
        }

        function listMonitors(): string {
            return root.listMonitors();
        }

        target: "kwin"
    }
}
