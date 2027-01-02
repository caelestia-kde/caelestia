# KWin port architecture

The C++ plugin behind the shell's KWin integration, and the API it exposes to QML.

![The Caelestia shell](../../assets/screenshots/desktop.webp)

## Why the plugin exists

The port began with a "fake Hyprland" layer: a KWin script that pushed window data over D-Bus, a Python daemon that listened, and a mock `hyprctl` that returned Hyprland-shaped JSON. Every window operation crossed two process boundaries, and the shell saw little of KDE's own API.

An interim version dropped the daemon and ran `qdbus6` through `QProcess` to inject temporary KWin scripts. That removed one hop, but window state still arrived over D-Bus and depended on external processes.

The current plugin talks to KWin and Wayland in-process:

- `KWinActiveWindowBridge` binds the `plasma-window-management` Wayland protocol through `PlasmaWindows`. It tracks the active window, the global window list and window states without D-Bus round trips or script injection.
- `KWinWorkspaceState` reads the virtual desktop manager over D-Bus and follows trackpad swipes through a `QLocalSocket` server (`caelestia-workspace-tracker`).
- `GlobalShortcut` registers system-wide keys with `kglobalaccel` from C++.

## Compiled KWin effects

Two binary effects are installed into KWin's effect plugin directory, both built against
the running KWin version and rebuilt when it changes:

- `kwin_workspace_tracker`, built from `shell/kwin-effects/workspace-tracker`, exports the
  per-output desktop state and swipe offset to the shell.
- `kwin4_effect_shapecorners`, the upstream KDE-Rounded-Corners effect built from the pinned
  revision in `scripts/kde-rounded-corners-revision`, rounds application windows. The shell
  owns its configuration: `WindowRoundingBridge` writes `[Plugins]` and `[Round-Corners]` in
  `kwinrc`, sets the active outline to `m3primary` and the inactive outline to
  `m3outlineVariant`, follows the appearance rounding scale, keeps maximized and tiled
  windows rounded, and leaves fullscreen windows square. While the effect is loaded the
  bridge turns off Darkly's `RoundedCorners`, restoring its previous value when the effect
  is disabled, fails to load, or is uninstalled. The Nexus toggle is
  `GlobalConfig.appearance.windowRounding`.

## QML API

The C++ singletons are exposed to QML as `Caelestia.*`.

### DesktopPort

The shell's desktop-port entry point is the `DesktopPort` singleton in the `Caelestia.Port` module. Its effects noun owns named desktop effects and their snapshot/restore:

- `DesktopPort.applyEffects(token, { blur, animations })` captures the current KWin/KDE values under `token` the first time, writes the requested values, and reconfigures KWin.
- `DesktopPort.restoreEffects(token)` writes the captured values back and removes the snapshot.
- `DesktopPort.hasEffectsSnapshot(token)` and `DesktopPort.effects` expose the snapshot presence and current named values.

Game Mode and Performance Presets use this interface, so no QML for those paths calls `kreadconfig6`, `kwriteconfig6`, or `qdbus6` for effects. The port adopts the legacy `$XDG_CACHE_HOME/caelestia/gamemode-state` and `$XDG_STATE_HOME/caelestia/performance-presets-kwin` snapshots into the effects directory on startup and removes them, so an update while either effect was applied still restores the previous KWin values. `KwinEffectsBackend` is the real KDE adapter; `caelestia-port-test` drives the contract tests against an in-memory backend.

### WorkspacesPort

The workspaces noun is `DesktopPort.workspaces`, a `WorkspacesPort` backed by a `WorkspacesBackend` adapter. It exposes the desktop list (`list`), the active desktop (`activeId`), per-output active desktops (`activeByOutput`), swipe offsets, showing-desktop state, and the id/index helpers. Actions are `switchTo`, `createWorkspace`, `removeWorkspace`, `setDesktop`, `nextDesktop`, `previousDesktop`, and `setShowingDesktop`; `activeWorkspaceFor`, `activeWorkspaceUuidFor`, and `workspaceOnOtherScreen` carry the per-screen rules. `trackerStatus` (`ok`, `missing`, or `unknown`) and `trackerDetail` report whether the workspace-tracker effect is usable; `refreshTracker()` asks KWin and attempts to load the effect once. `WorkspaceTrackerGuard` polls that interface instead of running a shell script.

`KwinWorkspacesBackend` wraps `KWinWorkspaceState`; `FakeWorkspacesBackend` drives the contract tests in `caelestia-port-test`. Workspace QML asks `DesktopPort.workspaces` instead of `Kwin`. Hyprland special workspaces (`special:`) are not part of this interface.

### MonitorsPort

The monitors noun is `DesktopPort.monitors`, a `MonitorsPort` backed by a `MonitorsBackend` adapter. It exposes the monitor list (`list`, with id, name, focused state, scale, geometry, and active workspace), the screen count (`count`, answered by `MonitorsBackend::monitorCount()` without building the list), the focused monitor (`focused`, `focusedName`), the active and cursor outputs (`activeOutputName`, `setActiveOutputName`, `cursorOutputName`, `focusedOutputName`), and fullscreen output state (`fullscreenOutputs`, the reactive `hasFullscreen` property, and `hasFullscreenOn(name)`). `forScreen(name)` and `hasScreen(name)` look up an output by connector name. Bindings that call the `hasFullscreenOn` or `forScreen` query methods must also read the reactive state they depend on (`fullscreenOutputs` or `list`) so QML invalidates them.

`KwinMonitorsBackend` combines `QGuiApplication` screens with `KWinActiveWindowBridge` output and fullscreen state; `FakeMonitorsBackend` drives the contract tests. QML asks the monitors noun instead of reading monitor state from `Kwin`.

### WindowsPort

The windows noun is `DesktopPort.windows`, a `WindowsPort` backed by a `WindowsBackend` adapter. It exposes active, last-active and window-list state, pending/highlighted addresses, workspace-scoped queries (`windowsForWorkspace`, `isWindowOnWorkspace`, `filterWindows`), app matching (`classNamesApp`, `windowMatchesApp`, `isIgnoredWindow`), screen policy (`openedApp`, `hasWindowOverlapping`, `windowHidesDesktopWidgets`), window actions (`focusWindow`, `closeWindow`, `minimizeWindow`, `maximizeWindow`, `raiseWindow`, `setWindowDesktop`, `sendToOutput`, `setFullscreen`, `setMaximized`, `requestMove`, `requestResize`, `setWindowProperty`, `highlightWindow`, `clearHighlight`, `showAppMenu`, `refreshWindows`), and minimize-geometry publication (`setMinimizeGeometry`, `clearMinimizeGeometry`). `setWindowDesktop` accepts a 1-based desktop index, `-1` for the current desktop, and `-2` for all desktops. `sendToOutput` hops one screen at a time until the window reaches the named output.

`KwinWindowsBackend` wraps `KWinActiveWindowBridge`, hides the XWayland video bridge helper, and owns the minimize-geometry publication lifecycle behind `setMinimizeGeometry(anchor, address, x, y, width, height)` and `clearMinimizeGeometry(anchor, address)`: published-rectangle deduplication, watched-window cleanup, and preferred surface handling. The narrow `MinimizeGeometrySurface` helper in Services owns the Plasma/Wayland surface lookup and handle set/clear so the Port does not include the generated protocol headers or private Qt Wayland headers. `FakeWindowsBackend` drives the contract tests. Window and monitor QML asks `DesktopPort.windows` and `DesktopPort.monitors` instead of `Kwin`. QML bindings that call stateful query methods such as `openedApp`, `filterWindows`, or `windowHidesDesktopWidgets` must also read the reactive state they depend on (`windowList`, `activeWindow`, `workspaces.list`, `workspaces.activeId`, `workspaces.activeByOutput`, and `monitors.count` for `filterWindows`) so the binding re-evaluates; pure matchers such as `classNamesApp` and `windowMatchesApp` need no trigger. `DockManager` publishes its computed minimize rectangles through `DesktopPort.windows`, and `WindowsApi.geometry` exposes a narrow `setGeometry`/`clearGeometry` compatibility facade backed by those methods instead of the retired `Caelestia.Services.MinimizeGeometry` singleton.

### ShortcutsPort

The shortcuts noun is `DesktopPort.shortcuts`, a `ShortcutsPort` backed by a `ShortcutsBackend` adapter. It exposes the keybinds model (`keybinds`, `initialized`, `load`, `query`, `getKey`, `setKey`, `resetKey`, `getKeyCollision`, `getKeyCollisionForPart`, `collisionForKey`), shortcut registration by id (`registerShortcut`, `updateShortcut`, `unregisterShortcut`), `activate(action)` for KWin shortcuts, and `blockGlobalShortcuts(blocked)`. Signals mirror the old model (`keybindsChanged`, `initializedChanged`, `loaded`) plus `shortcutActivated(id)` and `globalShortcutsBlockedChanged(blocked)`.

`KwinShortcutsBackend` wraps `KeybindsModel`, `GlobalShortcut`, and `kglobalaccel`; `FakeShortcutsBackend` drives the contract tests. `CustomShortcut`, the shortcut settings pages, `KeyCaptureDialog`, and `Shortcuts.qml` ask the port instead of importing Hyprland, reading `HYPRLAND_INSTANCE_SIGNATURE`, invoking `qdbus6`, or naming `GlobalShortcut`/`KeybindsModel`.

### KeyboardPort

The keyboard noun is `DesktopPort.keyboard`, a `KeyboardPort` backed by a `KeyboardBackend` adapter. It exposes `layouts`, `activeIndex`, `activeLabel`, `activeShortLabel`, `capsLock`, `numLock`, `started`, and `start`, `refresh`, `switchTo`, `shortLabel`. `KwinKeyboardBackend` reads `org.kde.keyboard` over QtDBus and lock state through `KModifierKeyInfo`; `FakeKeyboardBackend` drives the contract tests. The bar lock icons, layout indicator, lock-status popout, `KbLayout` facade, and layout model ask the port instead of shelling out to `qdbus6` or reading `Kwin` keyboard properties.

### CompositorPort

The compositor noun is `DesktopPort.compositor`, a `CompositorPort` backed by a `CompositorBackend` adapter. It exposes the compositor capability (`desktopName`, `isKde`), KWin effects (`loadedEffects`, `refreshEffects`, `setEffectLoaded`, `reconfigure`), semantic KWin settings (`betterBlurDxEnabled`, `setMagicLampEnabled`, `setTabBoxHighlightWindows`, `setTabBoxCurrentDesktopOnly`, `setTabBoxAllScreens`, `setTabBoxShowMinimized`), and `runScript(path, body)` with a `scriptFinished(ok)` signal.

`KwinCompositorBackend` reads and writes `kwinrc` with `KSharedConfig`, calls KWin's effects and scripting D-Bus interfaces, and falls back through `XDG_CURRENT_DESKTOP` / `XDG_SESSION_DESKTOP` for the capability query; `FakeCompositorBackend` drives the contract tests. Accessibility, the desktop background layer, system info, Krohnkite's magic lamp, the tab switcher settings, and window placement ask this noun instead of naming KWin, reading `XDG_CURRENT_DESKTOP`, or shelling out to `qdbus6`/`kreadconfig6`/`kwriteconfig6`.

### DesktopSettingsPort

The desktop-settings noun is `DesktopPort.settings`, a `DesktopSettingsPort` backed by a `DesktopSettingsBackend` adapter. It exposes the lock-screen display (`lockScreenDisplay`, `setLockScreenDisplay`), lock-screen wallpaper (`lockScreenWallpaper`, `setLockScreenWallpaper`), face-authenticator toggle (`setFaceAuthEnabled`), web shortcut provider (`webSearchProvider`, `setWebSearchProvider`), and Plasma wallpaper bridge (`setPlasmaWallpaper`).

`KwinDesktopSettingsBackend` reads and writes `kscreenlockerrc` and `kuriikwsfilterrc` with `KSharedConfig`, calls Plasma's `evaluateScript` D-Bus interface for the desktop wallpaper, and emits KUriFilter's reconfigure signal; `FakeDesktopSettingsBackend` drives the contract tests. The lock-screen and display pages, face-auth setup, wallpaper service, and web-search service ask this noun instead of spawning `kreadconfig6`/`kwriteconfig6` or `qdbus6`. Session actions such as logout continue to use the existing `SessionManager` service in `Caelestia.Services`.

### Testing the seam

UI behaviour is assured where the adapters meet, so the shell's QML stays free to change:

- `caelestia-port-test` (`shell/plugin/tests/port-test.cpp`) drives every port noun through fake backends: state reads, signals, actions, failure injection, and the matching rules (`classNamesApp`, `windowMatchesApp`, `isIgnoredWindow`, `workspaceOnOtherScreen`), including the windows port's minimize-geometry publication and clear calls. It runs in CI's sanitizer job with `-DCAELESTIA_BUILD_PORT_TESTS=ON`.
- Pure policy modules are run under Node from the shell tests (`check_js` in `tests/helpers.sh`): `DockTiles.js`, `DockState.js`, `DockHover.js`, `DockGeometry.js`, `Workspaces.js`, `screenorder.js`, and similar state helpers hold the logic that QML binds to.
- `.github/scripts/check_qml_seam.py` enforces the boundary: QML may not name `Kwin`/`Hypr`, spawn compositor tools, read the Hyprland environment, or reach the plugin's bridge singletons (`KWinActiveWindowBridge`, `KWinWorkspaceState`, `KeybindsModel`, `GlobalShortcut`). Its `.github/ci-baselines/qml-seam.txt` budget may only shrink.
- `.github/scripts/check_source_grep.py` keeps the test suite's static source-assertion budget in `.github/ci-baselines/source-grep.txt` shrinking. Assertions that grep QML expressions, function names or C++ implementation lines are replaced by seam contract tests or pure-module tests rather than added.
- Runtime proof stays with the installed runtime smoke on the self-hosted VM; the fast test suite does not need a compositor.

### KWinActiveWindowBridge

Real-time window, monitor and window-list state from Plasma Window Management, now behind `WindowsPort` and `MonitorsPort`.

Properties:

- `activeWindow` (`QVariantMap`): the focused window. Fields: `address` (string UUID), `title`, `class` (app id), `fullscreen`, `maximized`, `minimized`, `keepAbove`, `onAllDesktops`.
- `activeOutputName` (`QString`): the output the active window is on.
- `windowList` (`QVariantList`): every window. Each map carries `address`, `title`, `class`, `floating`, `fullscreen`, `maximized`, `minimized`, `keepAbove`, `onAllDesktops`, `output`, `workspace`, `x`, `y`, `width`, `height`.

Methods:

- `focusWindow(address)`
- `closeWindow(address)`
- `minimizeWindow(address)`
- `maximizeWindow(address, horz = true, vert = true)`
- `setMaximized(address, maximized)`
- `setFullscreen(address, fullscreen)`
- `requestMove(address)`: restore and activate the window, then start KWin's interactive move (`org_kde_plasma_window.request_move`).
- `requestResize(address)`: restore and activate the window, then start KWin's interactive resize (`org_kde_plasma_window.request_resize`). Both wait until a closing context menu has dropped its pointer grab and a minimized window is mapped again.
- `raiseWindow(address)`
- `setWindowProperty(address, property, enable)`: `keep_above`, `keep_below`, `skip_taskbar`, `demands_attention`.
- `setWindowDesktop(address, desktopId)`: a 1-based desktop index, `-1` for the current desktop, `-2` for all desktops.
- `setActiveOutputName(outputName)`
- `refreshWindows()`: kept for backward compatibility.

### KWinWorkspaceState

Virtual desktops and trackpad swipe state.

Properties:

- `activeId` (`int`): the active desktop, 1-based.
- `workspaces` (`QVariantList`): each map carries `id` (string UUID), `name`, `index` (1-based) and `active`.
- `swipeOffset` (`double`): the fractional offset of a swipe in progress, for animations.

Methods:

- `switchTo(id)`: accepts a UUID, an id or a name.
- `createWorkspace(name = "")`
- `removeWorkspace(id)`
- `setDesktop(desktopId)`: 1-based index.
- `nextDesktop()` / `previousDesktop()`: wrap at the ends.

### GlobalShortcut

Registers a shortcut through `kglobalaccel`.

Properties: `name`, `key` (semicolon-separated multi-key), `description`.
Signal: `activated()`.

### KeybindsModel and GlobalShortcutDispatcher

- `GlobalShortcutDispatcher` relays signals between instances and keeps the collision index (`key → friendly label`), backed by `stolen-shortcuts.json`.
- `KeybindsModel` is a `QAbstractListModel` that loads defaults, merges overrides from `${XDG_CONFIG_HOME:-~/.config}/caelestia/keybinds.json`, and drives the Nexus shortcut manager.

Full detail on stealing, conflicts, crash recovery, the diff-based update and the Nexus UI is in [`shortcut_architecture.md`](shortcut_architecture.md).

## How shortcuts load

`Shortcuts.qml` under `shell/modules/` declares every built-in shortcut through the `CustomShortcut` wrapper in `shell/components/misc/`. The wrapper registers the binding through `DesktopPort.shortcuts`, which delegates to `KwinShortcutsBackend` and KDE's global shortcut daemon.

See [`shortcut_architecture.md`](shortcut_architecture.md) for the loading pipeline and the override file.
