pragma Singleton

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Port

// The workspace-tracker effect is compiled against KWin's internals, so a KDE
// update can leave the installed binary unloadable and the shell silently
// without per-output desktops.
Singleton {
    id: root

    function report(detail: string): void {
        if (detail === memory.announced)
            return;

        memory.announced = detail;
        // The toast is one elided title line above a box ~410px wide, so the message
        // stays to a sentence: what KWin refused, and the one command that fixes it.
        Toaster.toast(qsTr("Desktop tracking is off"), qsTr("KWin refused the workspace tracker (%1). Run caelestia update.").arg(detail), "extension_off", Toast.Warning);
    }

    function check(): void {
        if (DesktopPort.workspaces.trackerStatus === "ok") {
            memory.announced = "";
            return;
        }
        if (DesktopPort.workspaces.trackerStatus !== "missing")
            return;

        const detail = String(DesktopPort.workspaces.trackerDetail ?? "").trim();
        const reason = detail.length > 0 ? detail : qsTr("no reason given");
        console.warn(`[WorkspaceTrackerGuard] workspace tracker not loaded: ${reason}`);
        root.report(reason);
    }

    PersistentProperties {
        id: memory

        property string announced: ""

        reloadableId: "workspaceTracker"
    }

    Connections {
        function onTrackerChanged(): void {
            root.check();
        }

        target: DesktopPort.workspaces
    }

    Timer {
        interval: 5000
        running: true

        onTriggered: {
            DesktopPort.workspaces.refreshTracker();
            root.check();
        }
    }
}
