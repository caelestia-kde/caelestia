pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.Services
import Caelestia.Port
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    property string skwdKeybind: DesktopPort.shortcuts.getKey("skwd-wall")
    property string caelestiaKeybind: DesktopPort.shortcuts.getKey("wallpaper")
    readonly property bool isSkwdOverridden: root.skwdKeybind !== "Meta+X"
    readonly property bool isCaelestiaOverridden: root.caelestiaKeybind !== "Meta+Ctrl+T"

    readonly property var cfg: monitorTarget.targetScreen ? GlobalConfig.forScreen(monitorTarget.targetScreen).background : GlobalConfig.background

    readonly property bool isQuickshell: root.cfg.wallpaperEngine === "quickshell" || (root.cfg.wallpaperEngine === "auto" && !Wallpapers.hasSkwd)
    readonly property bool isSkwd: Wallpapers.hasSkwd && root.cfg.wallpaperEngine !== "quickshell" && root.cfg.wallpaperEngine !== "waywallen"
    readonly property bool isPlasma: root.cfg.wallpaperEngine === "waywallen" || (!Wallpapers.hasSkwd && (root.cfg.wallpaperEngine === "skwd/plasma" || root.cfg.wallpaperEngine === "plasma"))

    readonly property list<MenuItem> engineItems: [
        MenuItem { text: qsTr("Auto") },
        MenuItem { text: qsTr("Quickshell") },
        MenuItem { text: qsTr("Waywallen") },
        MenuItem { text: qsTr("skwd / Plasma") }
    ]
    readonly property list<string> engineValues: ["auto", "quickshell", "waywallen", "skwd/plasma"]
    readonly property list<MenuItem> scalingItems: [
        MenuItem { text: qsTr("Crop") },
        MenuItem { text: qsTr("Fit") },
        MenuItem { text: qsTr("Stretch") }
    ]
    readonly property list<int> scalingValues: [Image.PreserveAspectCrop, Image.PreserveAspectFit, Image.Stretch]
    readonly property list<string> fallbackSettings: [
        "wallpaperEngine", "wallpaperFillMode", "spanScreens", "perScreenWallpapers", "wallpaperRecolor", "wallpaperRecolorStrength",
        "slideshowEnabled", "slideshowInterval", "slideshowRandom",
        "videoWallpaperPaused", "videoWallpaperSoundEnabled", "videoWallpaperPauseOnFullscreen",
        "videoWallpaperPauseOnTiled", "videoWallpaperPauseOnAllDisplays", "videoWallpaperMuteOnMedia"
    ]
    readonly property bool hasScreenWallpapers: {
        const paths = Wallpapers.screenPaths;
        return Quickshell.screens.some(screen => paths[screen.name] !== undefined);
    }
    property FileDialog screenDialog: FileDialog {
        title: qsTr("Wallpaper for %1").arg(root.pendingScreen)
        filterLabel: qsTr("Media files")
        filters: Images.validImageExtensions.concat(Images.validVideoExtensions)
        onAccepted: path => Wallpapers.setScreenWallpaper(root.pendingScreen, path)
    }
    property string pendingScreen: ""

    function setFallbackOption(setting: string, value: var, saveNow = true): void {
        root.cfg[setting] = value;
        if (saveNow)
            GlobalConfig.save();
    }

    function screenFillModeFor(screenName: string): int {
        const mode = Wallpapers.fillModeFor(screenName);
        return mode >= 0 ? mode : root.cfg.wallpaperFillMode;
    }

    function chooseScreenWallpaper(screenName: string): void {
        root.pendingScreen = screenName;
        screenDialog.open();
    }

    function resetFallbackSettings(): void {
        for (const setting of root.fallbackSettings)
            root.cfg.resetOption(setting);
        GlobalConfig.save();
    }

    function openSkwd(section: string): void {
        const target = section ? section : "";
        const script =
            'if ! command -v skwd-helm >/dev/null 2>&1; then ' +
            '    command -v skwd-wall-v2 >/dev/null 2>&1 && exec skwd-wall-v2 || exec skwd-wall; ' +
            '    exit 0; ' +
            'fi; ' +
            'if ! skwd-helm ui state >/dev/null 2>&1; then ' +
            '    (command -v skwd-wall-v2 >/dev/null 2>&1 && setsid skwd-wall-v2 </dev/null >/dev/null 2>&1 || setsid skwd-wall </dev/null >/dev/null 2>&1) & ' +
            '    for i in $(seq 1 30); do ' +
            '        sleep 0.1; ' +
            '        if skwd-helm ui state >/dev/null 2>&1; then break; fi; ' +
            '    done; ' +
            'fi; ' +
            'skwd-helm ui show >/dev/null 2>&1 || true; ' +
            'skwd-helm ui dismiss >/dev/null 2>&1 || true; ' +
            (target !== "" ? `skwd-helm ui open "${target}";` : "");

        Launch.exec(["sh", "-c", script]);
    }

    function openCaptureDialog(name: string, currentKey: string, targetItem: var): void {
        dialogLoader.active = true;
        dialogLoader.item.shortcutName = name;
        dialogLoader.item.currentKey = currentKey;
        dialogLoader.item.targetItem = targetItem;
        dialogLoader.item.open();
    }

    isSubPage: true
    title: qsTr("Wallpaper Settings")

    headerActions: [
        IconTextButton {
            id: resetBtn

            property bool armed: false

            text: resetBtn.armed ? qsTr("Sure?") : qsTr("Reset settings")
            icon: "restart_alt"
            type: resetBtn.armed ? TextButton.Filled : TextButton.Tonal
            onClicked: {
                if (resetBtn.armed) {
                    resetBtn.armed = false;
                    resetArmTimer.stop();
                    if (root.isSkwd)
                        Launch.exec(["bash", Quickshell.shellPath("scripts/export-plasma-config.sh"), "skwd"]);
                    else
                        root.resetFallbackSettings();
                } else {
                    resetBtn.armed = true;
                    resetArmTimer.start();
                }
            }

            Timer {
                id: resetArmTimer

                interval: 3000
                onTriggered: resetBtn.armed = false
            }
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Connections {
            function onKeybindsChanged(): void {
                root.skwdKeybind = DesktopPort.shortcuts.getKey("skwd-wall");
                root.caelestiaKeybind = DesktopPort.shortcuts.getKey("wallpaper");
            }

            target: DesktopPort.shortcuts
        }

        Loader {
            id: dialogLoader

            active: false
            sourceComponent: KeyCaptureDialog {
                onConfirm: (name, newKey) => {
                    DesktopPort.shortcuts.setKey(name, newKey);
                }
                onClear: (name) => {
                    DesktopPort.shortcuts.setKey(name, "");
                }
                onUnblocked: {
                    dialogLoader.active = false;
                }
            }
        }

        MonitorTargetSelector {
            id: monitorTarget

            configNode: root.cfg
        }

        SettingsSection {
            SelectRow {
                label: qsTr("Wallpaper engine")
                subtext: qsTr("Select which engine renders the desktop wallpaper")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "wallpaperEngine" })
                menuItems: root.engineItems
                active: {
                    const idx = root.engineValues.indexOf(root.cfg.wallpaperEngine);
                    return root.engineItems[Math.max(0, idx)];
                }
                onSelected: item => root.setFallbackOption("wallpaperEngine", root.engineValues[root.engineItems.indexOf(item)])
            }
        }

        SettingsSection {
            visible: root.isSkwd

            SettingsRow {
                icon: "info"
                wrapSubtext: true
                label: qsTr("Managed by skwd-wall")
                subtext: qsTr("Wallpaper settings and effects are configured directly through skwd-wall.")
            }

            NavRow {
                icon: "settings"
                label: qsTr("General Settings")
                status: qsTr("Configure wallpaper engine and display options")
                onClicked: root.openSkwd("settings")
            }

            NavRow {
                icon: "tune"
                label: qsTr("Wallpaper Mixer")
                status: qsTr("Blend and layer multiple wallpapers")
                onClicked: root.openSkwd("mixer")
            }

            NavRow {
                icon: "auto_fix_high"
                label: qsTr("Shaders & Effects")
                status: qsTr("Post-processing, blur, and visual filters")
                onClicked: root.openSkwd("effects")
            }
        }

        SettingsSection {
            visible: root.isPlasma

            SettingsRow {
                icon: "info"
                wrapSubtext: true
                label: root.cfg.wallpaperEngine === "waywallen" ? qsTr("Managed by Waywallen") : qsTr("Managed by KDE Plasma")
                subtext: root.cfg.wallpaperEngine === "waywallen"
                    ? qsTr("Waywallen renders the wallpaper through the Plasma plugin while Caelestia desktop widgets stay active. Configure wallpapers in the Waywallen app.")
                    : qsTr("skwd-wall is not installed, so wallpaper settings are managed by the Plasma desktop environment.")
            }
        }

        SettingsSection {
            visible: root.isQuickshell

            SettingsRow {
                icon: "info"
                wrapSubtext: true
                label: qsTr("Managed by Quickshell")
                subtext: Wallpapers.hasSkwd ? qsTr("The built-in wallpaper renderer is active. Plasma widgets like visualizer are not visible.") : qsTr("The built-in wallpaper renderer is used because skwd-wall is not installed. Plasma widgets like visualizer are not visible.")
            }

            SelectRow {
                enabled: !root.cfg.perScreenWallpapers
                opacity: enabled ? 1 : 0.5
                label: qsTr("Wallpaper scaling")
                subtext: qsTr("How the wallpaper image fits the screen")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "wallpaperFillMode" })
                menuItems: root.scalingItems
                active: root.scalingItems[Math.max(0, root.scalingValues.indexOf(root.cfg.wallpaperFillMode))]
                onSelected: item => root.setFallbackOption("wallpaperFillMode", root.scalingValues[root.scalingItems.indexOf(item)])
            }

            ToggleRow {
                enabled: !root.cfg.perScreenWallpapers
                opacity: enabled ? 1 : 0.5
                text: qsTr("Span across screens")
                subtext: qsTr("Draw one picture over the whole desktop instead of the same crop on every screen")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "spanScreens" })
                checked: root.cfg.spanScreens
                onToggled: {
                    root.setFallbackOption("spanScreens", checked, false);
                    if (checked)
                        root.setFallbackOption("perScreenWallpapers", false, false);
                    GlobalConfig.save();
                }
            }
        }

        SettingsSection {
            title: qsTr("Per-screen wallpapers")
            visible: root.isQuickshell

            ToggleRow {
                text: qsTr("Enable per-screen wallpapers")
                subtext: qsTr("Give any monitor its own picture and scaling; the others keep the shared wallpaper")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "perScreenWallpapers" })
                checked: root.cfg.perScreenWallpapers
                onToggled: {
                    root.setFallbackOption("perScreenWallpapers", checked, false);
                    if (checked)
                        root.setFallbackOption("spanScreens", false, false);
                    GlobalConfig.save();
                }
            }

            Repeater {
                model: root.cfg.perScreenWallpapers ? Quickshell.screens.filter(s => monitorTarget.targetScreen === "" || s.name === monitorTarget.targetScreen) : []

                SettingsSection {
                    required property var modelData

                    Layout.topMargin: Tokens.spacing.extraSmall
                    Layout.bottomMargin: Tokens.spacing.extraSmall

                    NavRow {
                        icon: "monitor"
                        label: modelData.name
                        status: (Wallpapers.screenPaths[modelData.name] || "").split("/").pop() || qsTr("Using the shared wallpaper")
                        onClicked: root.chooseScreenWallpaper(modelData.name)
                    }

                    SelectRow {
                        label: qsTr("Scaling")
                        subtext: qsTr("How this monitor's picture fits its screen")
                        menuItems: root.scalingItems
                        active: root.scalingItems[Math.max(0, root.scalingValues.indexOf(root.screenFillModeFor(modelData.name)))]
                        onSelected: item => Wallpapers.setScreenFillMode(modelData.name, root.scalingValues[root.scalingItems.indexOf(item)])
                    }
                }
            }

            NavRow {
                visible: root.cfg.perScreenWallpapers && root.hasScreenWallpapers && monitorTarget.targetScreen === ""
                icon: "restart_alt"
                label: qsTr("Reset per-screen wallpapers")
                status: qsTr("Use the shared wallpaper on every monitor again")
                onClicked: Wallpapers.clearScreenWallpapers()
            }
        }

        SettingsSection {
            title: qsTr("Shaders & Effects")
            visible: root.isQuickshell

            ToggleRow {
                text: qsTr("Recolor wallpaper")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "wallpaperRecolor" })
                checked: root.cfg.wallpaperRecolor
                onToggled: root.setFallbackOption("wallpaperRecolor", checked)
            }

            SliderRow {
                icon: ""
                label: qsTr("Recolor strength")
                valueLabel: Math.round(value * 100) + "%"
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "wallpaperRecolorStrength" })
                value: root.cfg.wallpaperRecolorStrength
                enabled: root.cfg.wallpaperRecolor
                onMoved: v => root.setFallbackOption("wallpaperRecolorStrength", v, false)
                onReleased: () => GlobalConfig.save()
            }
        }

        SettingsSection {
            title: qsTr("Video Wallpapers")
            visible: root.isQuickshell

            ToggleRow {
                text: qsTr("Pause video wallpapers")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperPaused" })
                checked: root.cfg.videoWallpaperPaused
                onToggled: root.setFallbackOption("videoWallpaperPaused", checked)
            }
            ToggleRow {
                text: qsTr("Enable video audio")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperSoundEnabled" })
                checked: root.cfg.videoWallpaperSoundEnabled
                onToggled: root.setFallbackOption("videoWallpaperSoundEnabled", checked)
            }
            ToggleRow {
                text: qsTr("Pause video on fullscreen")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperPauseOnFullscreen" })
                checked: root.cfg.videoWallpaperPauseOnFullscreen
                onToggled: root.setFallbackOption("videoWallpaperPauseOnFullscreen", checked)
            }
            ToggleRow {
                text: qsTr("Pause video on tiled windows")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperPauseOnTiled" })
                checked: root.cfg.videoWallpaperPauseOnTiled
                onToggled: root.setFallbackOption("videoWallpaperPauseOnTiled", checked)
            }
            ToggleRow {
                text: qsTr("Pause video on all displays")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperPauseOnAllDisplays" })
                checked: root.cfg.videoWallpaperPauseOnAllDisplays
                onToggled: root.setFallbackOption("videoWallpaperPauseOnAllDisplays", checked)
            }
            ToggleRow {
                text: qsTr("Mute video when media plays")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "videoWallpaperMuteOnMedia" })
                checked: root.cfg.videoWallpaperMuteOnMedia
                onToggled: root.setFallbackOption("videoWallpaperMuteOnMedia", checked)
            }
        }

        SettingsSection {
            title: qsTr("Playlists & Automation")
            visible: !root.isPlasma

            NavRow {
                visible: root.isSkwd
                icon: "slideshow"
                label: qsTr("Playlists & Slideshows")
                status: qsTr("Manage wallpaper playlists and transition intervals")
                onClicked: root.openSkwd("playlists")
            }

            NavRow {
                visible: root.isSkwd
                icon: "schedule"
                label: qsTr("Schedule & Timers")
                status: qsTr("Time-based wallpaper rules and schedules")
                onClicked: root.openSkwd("schedule")
            }

            ToggleRow {
                visible: root.isQuickshell
                text: qsTr("Wallpaper slideshow")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "slideshowEnabled" })
                checked: root.cfg.slideshowEnabled
                onToggled: root.setFallbackOption("slideshowEnabled", checked)
            }

            SliderRow {
                visible: root.isQuickshell
                icon: ""
                label: qsTr("Slideshow interval")
                valueLabel: qsTr("%1 min").arg(Math.max(1, Math.round(value * 60)))
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "slideshowInterval" })
                value: root.cfg.slideshowInterval
                enabled: root.cfg.slideshowEnabled
                onMoved: v => root.setFallbackOption("slideshowInterval", v, false)
                onReleased: () => GlobalConfig.save()
            }

            ToggleRow {
                visible: root.isQuickshell
                enabled: root.cfg.slideshowEnabled
                opacity: enabled ? 1 : 0.5
                text: qsTr("Random order")
                reset: ({ perScreen: monitorTarget.targetScreen !== "", node: root.cfg, setting: "slideshowRandom" })
                checked: root.cfg.slideshowRandom
                onToggled: root.setFallbackOption("slideshowRandom", checked)
            }
        }

        SettingsSection {
            title: qsTr("Shortcuts")

            ShortcutRow {
                actionName: "skwd-wall"
                label: qsTr("skwd-wall")
                status: qsTr("Launch skwd-wall wallpaper changer")
                keybind: root.skwdKeybind
                isOverridden: root.isSkwdOverridden
                isShell: true
                enabled: Wallpapers.hasSkwd
                opacity: enabled ? 1 : 0.5
                onAddClicked: target => root.openCaptureDialog("skwd-wall", root.skwdKeybind, target)
                onKeybindEdited: newKey => DesktopPort.shortcuts.setKey("skwd-wall", newKey)
                onResetClicked: DesktopPort.shortcuts.resetKey("skwd-wall")
            }

            ShortcutRow {
                actionName: "wallpaper"
                label: qsTr("Caelestia")
                status: qsTr("Launch Caelestia wallpaper changer")
                keybind: root.caelestiaKeybind
                isOverridden: root.isCaelestiaOverridden
                isShell: true
                onAddClicked: target => root.openCaptureDialog("wallpaper", root.caelestiaKeybind, target)
                onKeybindEdited: newKey => DesktopPort.shortcuts.setKey("wallpaper", newKey)
                onResetClicked: DesktopPort.shortcuts.resetKey("wallpaper")
            }
        }
    }
}
