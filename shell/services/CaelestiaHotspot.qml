pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.services

/// Hotspot backend for the shell's network UI.
///
/// NetworkManager's own AP mode claims the whole Wi-Fi device and turns the
/// station connection off. The helper instead keeps wlan0 associated and runs
/// the access point on a second virtual interface on the station's channel.
/// State is polled from the helper, never stored here, so the tile, the
/// settings page and a manual `dsh-hotspot` run always agree.
Singleton {
    id: root

    readonly property string helper: "/usr/local/sbin/dsh-hotspot"
    readonly property int minPasswordLength: 8

    property bool busy: false
    property bool enabled: false
    property string ssid: ""
    property bool supported: true
    property string lastError: ""

    property var pendingCallback: null
    property string actionError: ""

    function refresh(): void {
        if (root.busy || statusProcess.running)
            return;
        statusProcess.running = true;
    }

    function enable(name, password, callback): void {
        root.run(["on", name, password], callback);
    }

    function disable(callback): void {
        root.run(["off"], callback);
    }

    function run(args, callback): void {
        if (root.busy)
            return;
        root.busy = true;
        root.actionError = "";
        root.pendingCallback = callback ?? null;
        actionProcess.command = ["sudo", "-n", root.helper].concat(args);
        actionProcess.running = true;
    }

    function applyStatus(text): void {
        try {
            const state = JSON.parse(text);
            root.enabled = state.running === true;
            root.ssid = state.ssid ?? "";
        } catch (error) {
            // A transient read failure keeps the last known state.
        }
    }

    Component.onCompleted: root.refresh()

    Timer {
        interval: 6000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: statusProcess

        command: ["sudo", "-n", root.helper, "json"]

        stdout: StdioCollector {
            onStreamFinished: root.applyStatus(text)
        }
    }

    Process {
        id: actionProcess

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().length > 0)
                    console.info("hotspot:", text.trim());
            }
        }

        stderr: StdioCollector {
            onStreamFinished: root.actionError = text
        }

        onExited: (code) => {
            root.busy = false;
            const callback = root.pendingCallback;
            root.pendingCallback = null;
            root.refresh();
            if (!callback)
                return;
            if (code === 0)
                callback({ success: true });
            else
                callback({ success: false, error: root.actionError.trim() || qsTr("The hotspot helper failed") });
        }
    }

    IpcHandler {
        function start(): void {
            const { hotspotSsid, hotspotPassword } = GlobalConfig.services;
            root.enable(HotspotSwitch.resolveName(hotspotSsid), hotspotPassword, HotspotSwitch.report);
        }

        function stop(): void {
            root.disable(HotspotSwitch.report);
        }

        function toggle(): void {
            HotspotSwitch.toggle();
        }

        function status(): string {
            return JSON.stringify({
                enabled: root.enabled,
                busy: root.busy,
                ssid: root.ssid
            });
        }

        target: "hotspot"
    }
}
