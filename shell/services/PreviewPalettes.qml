pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.utils

// The palettes the wallpaper picker has already worked out, kept across restarts so a highlight
// is coloured at once. The ones still missing are rendered one at a time at low priority, in a
// work directory of their own so they never share a file with the preview the user waits for.
Singleton {
    id: root

    // ponytail: a picture replaced under the same name keeps its old preview until this file is
    // deleted; add the modification time to the key if that ever matters.
    readonly property string file: `${Paths.cache}/preview-palettes.json`
    property var palettes: ({})
    property var failed: ({})
    property var queue: []
    property string running
    property string runningKey

    function keyFor(source: string): string {
        // A smart scheme takes the mode and variant from the picture, so the ones in effect do
        // not reach the result.
        const scheme = Colours.smartArg.length === 0 ? ["smart"] : [Colours.currentLight, Colours.variant];
        return [source, Colours.flavour, Colours.intensity, ...scheme].join("|");
    }

    function get(source: string): string {
        return root.palettes[root.keyFor(source)] || "";
    }

    function put(key: string, text: string): void {
        if (text.trim() === "") {
            root.failed[key] = true;
            return;
        }
        if (Object.keys(root.palettes).length > 2000)
            root.palettes = ({});
        root.palettes[key] = text.trim();
        // Not restart(): a long run of renders would keep putting the save off.
        saveTimer.start();
    }

    function warm(sources: var): void {
        root.queue = sources;
        if (!proc.running)
            root.next();
    }

    function next(): void {
        while (root.queue.length > 0 && !GameMode.enabled) {
            const source = root.queue.shift();
            const key = root.keyFor(source);
            if (source === "" || root.palettes[key] || root.failed[key])
                continue;
            root.running = source;
            root.runningKey = key;
            proc.running = true;
            return;
        }
    }

    Process {
        id: proc

        command: ["nice", "-n", "19", "caelestia", "wallpaper", "-p", root.running, ...Colours.smartArg]
        environment: ({
                CAELESTIA_WORK_DIR: `${Paths.cache}/preview-work`
            })
        stdout: StdioCollector {
            onStreamFinished: root.put(root.runningKey, text)
        }
        onExited: Qt.callLater(root.next)
    }

    Timer {
        id: saveTimer

        interval: 5000
        onTriggered: store.setText(JSON.stringify(root.palettes))
    }

    FileView {
        id: store

        path: root.file
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root.palettes = Object.assign(JSON.parse(text() || "{}"), root.palettes);
            } catch (e) {
                console.warn("[PreviewPalettes] starting over:", e);
            }
        }
    }
}
