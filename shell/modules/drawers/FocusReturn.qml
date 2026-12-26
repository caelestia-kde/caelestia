pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Port
import qs.services

QtObject {
    id: root

    required property bool active

    property string focusReturn: ""
    property int workspaceReturn: -1

    readonly property Timer restore: Timer {
        interval: 250
        repeat: false

        onTriggered: {
            const address = root.focusReturn;
            root.cancel();
            if (!DesktopPort.windows.activeWindow?.address)
                DesktopPort.windows.focusWindow(address);
        }
    }

    readonly property Connections activeWindowWatcher: Connections {
        function onActiveWindowChanged(): void {
            if (DesktopPort.windows.activeWindow?.address)
                root.cancel();
        }

        target: Kwin
    }

    function cancel(): void {
        focusReturn = "";
        workspaceReturn = -1;
        restore.stop();
    }

    onActiveChanged: {
        if (active) {
            cancel();
            focusReturn = DesktopPort.windows.activeWindow?.address ?? "";
            workspaceReturn = DesktopPort.workspaces.activeId;
            return;
        }

        if (!focusReturn || DesktopPort.windows.pendingFocusAddress || (workspaceReturn !== -1 && DesktopPort.workspaces.activeId !== workspaceReturn)) {
            cancel();
            return;
        }

        restore.start();
    }
}
