pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    property string backend: "ppd"

    readonly property var activeBackend: backend === "asusd" ? asusdBackend : backend === "kernel" ? kernelBackend : ppdBackend
    readonly property int profile: activeBackend.profile
    readonly property var choices: activeBackend.choices

    function refresh(): void { detectProcess.running = true; }

    function setProfile(profile: int): void { activeBackend.set(profile); }

    function applyBackend(name: string): void {
        root.backend = name || "ppd";
        if (name === "asusd") {
            asusdBackend.ensure();
            asusdReadProcess.running = true;
        } else if (name === "kernel") {
            kernelBackend.refresh();
        }
    }

    Component.onCompleted: root.refresh()

    Connections {
        function onPluggedInChanged(): void { root.refresh(); }

        target: PowerState
    }

    Process {
        id: detectProcess

        command: ["sh", "-c", "busctl --system status org.freedesktop.UPower.PowerProfiles >/dev/null 2>&1 && { echo ppd; exit 0; }; systemctl is-enabled power-profiles-daemon.service 2>/dev/null | grep -qvxE 'masked|masked-runtime|not-found' && { echo ppd; exit 0; }; command -v gdbus >/dev/null && busctl --system status xyz.ljones.Asusd >/dev/null 2>&1 && { echo asusd; exit 0; }; [ -r /sys/firmware/acpi/platform_profile ] && { echo kernel; exit 0; }; echo ppd"]

        stdout: StdioCollector {
            id: detectOutput
        }

        onExited: exitCode => root.applyBackend(detectOutput.text.trim())
    }

    QtObject {
        id: ppdBackend

        readonly property int profile: PowerProfiles.profile

        readonly property var choices: PowerProfiles.hasPerformanceProfile ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance] : [PowerProfile.PowerSaver, PowerProfile.Balanced]

        function set(profile: int): void { PowerProfiles.profile = profile; }
    }

    QtObject {
        id: asusdBackend

        property int profile: PowerProfile.Balanced
        property var rawChoices: []

        readonly property var choices: [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance].filter(p => rawChoices.includes(rawValueFor(p)))

        function ensure(): void { if (!asusdWatchProcess.running) asusdWatchProcess.running = true; }

        function set(profile: int): void {
            asusdWriteProcess.command = ["busctl", "--system", "set-property", "xyz.ljones.Asusd", "/xyz/ljones", "xyz.ljones.Platform", "PlatformProfile", "u", String(rawValueFor(profile))];
            asusdWriteProcess.running = true;
        }

        function rawValueFor(profile: int): int {
            if (profile === PowerProfile.PowerSaver)
                return rawChoices.includes(2) ? 2 : 3;
            if (profile === PowerProfile.Performance)
                return 1;
            return 0;
        }

        function mapValue(value: int): int {
            if (value === 1)
                return PowerProfile.Performance;
            if (value === 2 || value === 3)
                return PowerProfile.PowerSaver;
            return PowerProfile.Balanced;
        }

        function applyRead(): void {
            const lines = asusdReadOutput.text.trim().split("\n");
            const profileMatch = (lines[0] || "").match(/^u (\d+)$/);
            if (profileMatch)
                profile = mapValue(parseInt(profileMatch[1], 10));
            const choiceTokens = (lines[1] || "").trim().split(/\s+/);
            rawChoices = choiceTokens[0] === "au" ? choiceTokens.slice(2).map(v => parseInt(v, 10)) : [];
        }

        function onMonitorLine(line: string): void {
            if (line.includes("does not have an owner")) {
                root.refresh();
            } else if (line.includes("is owned by")) {
                asusdReadProcess.running = true;
                if (root.backend !== "asusd") root.refresh();
            } else {
                const match = line.match(/'PlatformProfile': <uint32 (\d+)>/);
                if (match) profile = mapValue(parseInt(match[1], 10));
            }
        }
    }

    QtObject {
        id: kernelBackend

        property int profile: PowerProfile.Balanced

        readonly property var choices: []

        function set(profile: int): void {}

        function refresh(): void { kernelReadProcess.running = true; }

        function mapName(name: string): int {
            const n = name.trim();
            if (n === "quiet" || n === "low-power" || n === "cool")
                return PowerProfile.PowerSaver;
            if (n === "performance" || n === "balanced-performance")
                return PowerProfile.Performance;
            return PowerProfile.Balanced;
        }
    }

    Process {
        id: asusdReadProcess

        command: ["sh", "-c", "busctl --system get-property xyz.ljones.Asusd /xyz/ljones xyz.ljones.Platform PlatformProfile 2>/dev/null; busctl --system get-property xyz.ljones.Asusd /xyz/ljones xyz.ljones.Platform PlatformProfileChoices 2>/dev/null"]

        stdout: StdioCollector {
            id: asusdReadOutput
        }

        onExited: exitCode => asusdBackend.applyRead()
    }

    Process {
        id: asusdWriteProcess
    }

    Process {
        id: asusdWatchProcess

        command: ["gdbus", "monitor", "--system", "--dest", "xyz.ljones.Asusd", "--object-path", "/xyz/ljones"]

        stdout: SplitParser {
            onRead: line => asusdBackend.onMonitorLine(line)
        }
    }

    Process {
        id: kernelReadProcess

        command: ["cat", "/sys/firmware/acpi/platform_profile"]

        stdout: StdioCollector {
            onStreamFinished: kernelBackend.profile = kernelBackend.mapName(text)
        }
    }
}
