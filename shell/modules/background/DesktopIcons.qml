pragma ComponentBehavior: Bound

import "desktopicons"
import "desktopicons/LayoutEngine.js" as Engine
import QtQuick
import QtQuick.Effects
import Quickshell
import Caelestia.Config
import Caelestia.Port
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    required property ShellScreen screenData
    required property bool widgetsActive
    property Item wallpaper: null
    readonly property point gridOrigin: Qt.point(gridItem.x, gridItem.y)
    // The same origin in window coordinates: the layer that draws the cards' edges sits
    // above whatever a plugin paints over them, so it cannot measure from the grid itself.
    readonly property point widgetOrigin: Qt.point(root.x + gridOrigin.x, root.y + gridOrigin.y)
    // The selection box a drag draws, already in window coordinates: the icons item
    // measures from its own corner, while the layer that draws the box sits above the
    // background layers and cannot measure from it. Drawn inside the icons layer the box
    // would vanish under a plugin that repaints the wallpaper over the desktop.
    readonly property bool bandShown: bandArea.bandShown
    readonly property rect bandRect: Qt.rect(root.x + bandArea.bandRect.x, root.y + bandArea.bandRect.y, bandArea.bandRect.width, bandArea.bandRect.height)
    readonly property Item glass: glassLoader.item
    readonly property bool quickshellWallpaperActive: Config.background.wallpaperEnabled && !ContextMenuStore.editMode && !Config.background.disableQuickshellDesktop
    readonly property bool needsGlass: root.visible && !GameMode.enabled && root.widgetsActive && session.bigModel.count > 0 && root.cardTiles.some(t => t && t.visible && !t.frameless && !t.hiddenByContent)
    readonly property string fallbackGlassPath: {
        if (!root.needsGlass || root.quickshellWallpaperActive)
            return "";
        const path = Wallpapers.forScreen(root.screenData.name) || Wallpapers.actualCurrent;
        if (!path || Images.isVideo(path) || Images.isAnimated(path))
            return "";
        return path;
    }
    readonly property string fallbackGlassUrl: {
        const path = root.fallbackGlassPath;
        if (!path)
            return "";
        if (path.startsWith("file://"))
            return path;
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }
    property int glassRevision: 0
    readonly property int fallbackGlassFillMode: {
        const m = Wallpapers.fillModeFor(root.screenData.name);
        return m >= 0 ? m : Image.PreserveAspectCrop;
    }
    readonly property Item glassSourceItem: root.quickshellWallpaperActive ? root.wallpaper : (fallbackGlassImageLoader.item?.status === Image.Ready ? fallbackGlassImageLoader.item : null)

    readonly property var cardTiles: session.cardTiles
    readonly property bool renameActive: session.renameActive
    readonly property var renamingDelegate: session.renamingDelegate
    readonly property bool needsKeyboard: session.needsKeyboard

    readonly property real monitorScale: {
        void DesktopPort.monitors.list;
        const mon = DesktopPort.monitors.forScreen(screenData.name);
        if (mon && mon.scale && mon.scale > 0)
            return mon.scale;
        if (screenData && screenData.devicePixelRatio > 0)
            return screenData.devicePixelRatio;
        return 1.0;
    }

    readonly property real resolutionScale: {
        if (root.width <= 0 || root.height <= 0)
            return 1.0;
        const minDim = Math.min(root.width, root.height);
        if (minDim <= 768)
            return 0.85;
        if (minDim <= 900)
            return 0.92;
        if (minDim >= 2160 && monitorScale <= 1.0)
            return 1.5;
        if (minDim >= 1440 && monitorScale <= 1.0)
            return 1.25;
        return 1.0;
    }

    readonly property real effectiveScale: Math.max(0.75, Math.min(2.0, resolutionScale))
    readonly property int iconSize: Math.round(DesktopLayout.iconSize * effectiveScale)
    readonly property int nominalCellWidth: Math.round(iconSize + 36 * effectiveScale)
    readonly property int cellHeight: Math.round(iconSize + 56 * effectiveScale)
    readonly property int cols: Math.max(1, Math.floor(gridItem.areaWidth / nominalCellWidth))
    readonly property real cellWidth: gridItem.areaWidth / cols
    readonly property int rows: Math.max(1, Math.floor(gridItem.areaHeight / cellHeight))
    readonly property bool gridReady: gridItem.areaWidth > 0 && gridItem.areaHeight > 0

    function iconAt(x: real, y: real): bool {
        if (!visible)
            return false;
        if (session.openGroupId !== "")
            return true;
        const c = Math.floor((x - gridItem.x) / cellWidth);
        const r = Math.floor((y - gridItem.y) / cellHeight);
        const occ = session.cellOccupant(c, r, []);
        if (occ === "")
            return false;
        if (!session.iconsEnabled && !session.isWidgetKey(occ))
            return false;
        return true;
    }

    anchors.fill: parent
    visible: !session.screenConfig.disableQuickshellDesktop && session.screenConfig.enabled && !ContextMenuStore.editMode
    focus: true
    Keys.onPressed: event => session.handleKey(event)

    DesktopSession {
        id: session

        viewItem: root
        screenData: root.screenData
        glass: root.glass
        wallpaper: root.wallpaper
        glassRevision: root.glassRevision
        quickshellWallpaperActive: root.quickshellWallpaperActive
        widgetsActive: root.widgetsActive
        gridX: gridItem.x
        gridY: gridItem.y
        cols: root.cols
        rows: root.rows
        cellWidth: root.cellWidth
        cellHeight: root.cellHeight
        iconSize: root.iconSize
        gridReady: root.gridReady
        dragSource: dragSourceItem
        dragPreview: dragPreviewItem
        dragImageProbe: dragImageProbeItem
        groupPopup: groupPopupItem
    }

    Item {
        id: bandArea

        property point origin
        property var base: ({})
        readonly property real bandPadding: Tokens.padding.small

        // The box the drag draws. Its geometry lives here, next to the handler that
        // produces it, and DesktopOverlay draws it above the background layers.
        readonly property bool bandShown: bandDrag.active
        readonly property rect bandRect: {
            if (!bandDrag.active)
                return Qt.rect(0, 0, 0, 0);
            const p = bandDrag.centroid.position;
            return Qt.rect(Math.min(p.x, origin.x), Math.min(p.y, origin.y), Math.abs(p.x - origin.x), Math.abs(p.y - origin.y));
        }

        anchors.fill: parent

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: {
                session.grabKeyboard();
                session.keyboardActive = false;
                if (!(point.modifiers & Qt.ControlModifier))
                    session.clearSelection();
            }
        }

        DragHandler {
            id: bandDrag

            target: null
            acceptedButtons: Qt.LeftButton
            enabled: session.openGroupId === ""
            onActiveChanged: {
                if (active) {
                    session.grabKeyboard();
                    if (root.renameActive)
                        root.renamingDelegate.commitRename();
                    bandArea.origin = centroid.pressPosition;
                    bandArea.base = (centroid.modifiers & Qt.ControlModifier) ? Object.assign({}, session.selection) : {};
                    session.selection = Object.assign({}, bandArea.base);
                }
            }
            onCentroidChanged: {
                if (!active)
                    return;
                const r = bandArea.bandRect;
                const hit = Engine.keysInRect(session.visiblePositionsTopLevel(), Qt.rect(r.x - gridItem.x, r.y - gridItem.y, r.width, r.height), root.cellWidth, root.cellHeight, bandArea.bandPadding, session.spans);
                const next = Object.assign({}, bandArea.base);
                for (const k of hit)
                    if (session.iconsEnabled || session.isWidgetKey(k))
                        next[k] = true;
                session.selection = next;
            }
        }

        WheelHandler {
            property real accumulated: 0

            acceptedModifiers: Qt.ControlModifier
            onWheel: event => {
                accumulated += event.angleDelta.y;
                if (Math.abs(accumulated) >= 120) {
                    DesktopLayout.stepIconSize(accumulated > 0 ? 1 : -1);
                    accumulated = 0;
                }
            }
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: drag => {
            session.adoptForeignDrag(drag);
            if (!drag.hasUrls && !session.isInternal(drag)) {
                drag.accepted = false;
                return;
            }
            drag.accept(session.isInternal(drag) ? Qt.MoveAction : Qt.CopyAction);
            session.updateDropPreview(drag.x, drag.y, session.isInternal(drag));
        }
        onPositionChanged: drag => {
            session.adoptForeignDrag(drag);
            session.updateDropPreview(drag.x, drag.y, session.isInternal(drag));
        }
        onExited: {
            session.clearDropPreview();
            session.resetForeignDrag();
        }
        onDropped: drop => {
            session.commitDrop(drop);
            session.resetForeignDrag();
        }
    }

    Loader {
        id: fallbackGlassImageLoader

        anchors.fill: parent
        visible: false
        active: root.fallbackGlassPath !== "" && root.width > 0 && root.height > 0

        sourceComponent: Image {
            asynchronous: true
            cache: false
            fillMode: root.fallbackGlassFillMode
            sourceSize: Qt.size(Math.max(1, Math.ceil(root.width / 4)), Math.max(1, Math.ceil(root.height / 4)))
            source: root.fallbackGlassUrl
            visible: false

            onStatusChanged: {
                if (status === Image.Ready)
                    root.glassRevision++;
            }
        }
    }

    Loader {
        id: glassLoader

        anchors.fill: parent
        visible: false
        active: !!root.glassSourceItem && root.needsGlass && !GameMode.enabled && root.widgetsActive && session.bigModel.count > 0

        onItemChanged: {
            if (item)
                root.glassRevision++;
        }

        sourceComponent: MultiEffect {
            source: ShaderEffectSource {
                id: wallpaperSource

                // Set only while this source has a window: Qt takes an extra reference on the source
                // item's window if this is set before the effect places it in a window, and never
                // releases it, which crashes the shell when the screen goes away.
                sourceItem: wallpaperSource.Window.window ? root.glassSourceItem : null
                textureSize: Qt.size(Math.max(1, Math.ceil(root.width / 4)), Math.max(1, Math.ceil(root.height / 4)))
            }
            blurEnabled: true
            blur: 1
            blurMax: 16
            autoPaddingEnabled: false
        }
    }

    Item {
        id: gridItem

        readonly property var barConfig: GlobalConfig.forScreen(root.screenData.name).bar
        readonly property bool barEnabled: !Strings.testRegexList(barConfig.excludedScreens, root.screenData.name)
        readonly property string barPosition: barConfig.position ?? Config.bar.position
        readonly property var barItem: Visibilities.bars.get(root.screenData.name)
        readonly property int borderZone: (barItem?.isIsland ?? barConfig.islands) ? 0 : Config.border.thickness
        readonly property int barZone: barEnabled ? (barItem?.exclusiveZone ?? (barConfig.persistent ? (Tokens.sizes.bar.innerWidth + Math.max(Tokens.padding.small, Config.border.thickness)) : borderZone)) : borderZone
        readonly property var screenExclusions: Visibilities.exclusionsFor(root.screenData)
        readonly property int sidebarZone: screenExclusions?.reserveSidebar ? Math.round(screenExclusions.sidebarWidth) : 0
        readonly property int baseMargin: Math.round(Tokens.padding.large * 0.5 * root.effectiveScale)
        readonly property int marginLeft: baseMargin + (barPosition === "left" ? barZone : borderZone) + (barPosition === "right" ? sidebarZone : 0)
        readonly property int marginRight: baseMargin + (barPosition === "right" ? barZone : borderZone) + (barPosition !== "right" ? sidebarZone : 0)
        readonly property int marginTop: baseMargin + (barPosition === "top" ? barZone : borderZone)
        readonly property int marginBottom: baseMargin + (barPosition === "bottom" ? barZone : borderZone)
        readonly property real areaWidth: root.width - marginLeft - marginRight
        readonly property real areaHeight: root.height - marginTop - marginBottom

        x: marginLeft
        y: marginTop
        width: root.cols * root.cellWidth
        height: root.rows * root.cellHeight

        Loader {
            anchors.fill: parent
            active: session.widgetEditMode

            sourceComponent: Item {
                Repeater {
                    model: root.cols + 1

                    StyledRect {
                        required property int index

                        x: index * root.cellWidth
                        width: 1
                        height: parent.height
                        color: Qt.alpha(Colours.palette.m3outline, 0.12)
                    }
                }

                Repeater {
                    model: root.rows + 1

                    StyledRect {
                        required property int index

                        y: index * root.cellHeight
                        width: parent.width
                        height: 1
                        color: Qt.alpha(Colours.palette.m3outline, 0.12)
                    }
                }
            }
        }

        Repeater {
            model: session.dropCells

            StyledRect {
                required property var modelData

                x: modelData.col * root.cellWidth + Tokens.padding.small / 2
                y: modelData.row * root.cellHeight + Tokens.padding.small / 2
                width: (modelData.w ?? 1) * root.cellWidth - Tokens.padding.small
                height: (modelData.h ?? 1) * root.cellHeight - Tokens.padding.small
                radius: Tokens.rounding.medium
                color: Qt.alpha(Colours.palette.m3primary, 0.12)
                border.width: 2
                border.color: Qt.alpha(Colours.palette.m3primary, 0.6)
            }
        }

        Repeater {
            model: session.bigModel

            BigItem {
                id: big

                readonly property var pos: session.displayPositions[key] ?? DesktopLayout.positions[key] ?? null

                controller: session
                widgetEditMode: session.widgetEditMode
                visible: (!isGroup || session.iconsEnabled) && pos !== null
                width: span.w * root.cellWidth
                height: span.h * root.cellHeight
                x: Math.max(0, Math.min(root.cols - span.w, pos?.col ?? 0)) * root.cellWidth
                y: Math.max(0, Math.min(root.rows - span.h, pos?.row ?? 0)) * root.cellHeight
                z: resizing ? 3 : 0
                selected: session.selection[key] === true && session.openGroupId === ""
                focusVisible: session.keyboardActive && session.focusKey === key && session.openGroupId === ""
                dimmed: session.dragGroup === "" && session.dragKeys.indexOf(key) !== -1
                mergeTarget: session.mergeKey === key

                Component.onCompleted: {
                    const next = Object.assign({}, session.tiles);
                    next[key] = big;
                    session.tiles = next;
                }
                Component.onDestruction: {
                    if (session.tiles[key] === big) {
                        const next = Object.assign({}, session.tiles);
                        delete next[key];
                        session.tiles = next;
                    }
                    session.finishRename(big);
                }

                onPressed: mouse => session.tilePressed(key, mouse)
                onClicked: mouse => session.tileClicked(key, mouse)
                onDoubleClicked: mouse => session.tileDoubleClicked(key, mouse)
                onContextMenuRequested: (x, y) => session.tileContextMenu(key, x, y)
                onDragRequested: session.beginDrag(key)
                onSettingsRequested: session.openWidgetSettings(key)

                Behavior on x {
                    Anim {}
                }

                Behavior on y {
                    Anim {}
                }

                Behavior on width {
                    Anim {}
                }

                Behavior on height {
                    Anim {}
                }
            }
        }

        Repeater {
            model: session.entriesModel

            IconTile {
                id: tile

                required property string key
                readonly property var pos: session.displayPositions[key] ?? DesktopLayout.positions[key] ?? null
                readonly property bool cut: !isGroup && session.cutUris.indexOf(entry?.url) !== -1

                isGroup: session.isGroupKey(key)
                entry: session.entryOf(key)
                groupName: session.groupOf(key)?.name ?? ""
                groupMembers: isGroup ? session.groupEntries(session.nameOf(key)) : []
                visible: session.iconsEnabled && pos !== null
                width: root.cellWidth
                height: root.cellHeight
                x: Math.max(0, Math.min(root.cols - 1, pos?.col ?? 0)) * root.cellWidth
                y: Math.max(0, Math.min(root.rows - 1, pos?.row ?? 0)) * root.cellHeight
                z: selected ? 2 : 1
                iconSize: root.iconSize
                materialYou: session.materialYou
                vibrant: session.vibrant
                vibrancy: session.vibrancy
                pointingCursor: DesktopLayout.singleClick
                selected: session.selection[key] === true && session.openGroupId === ""
                focusVisible: session.keyboardActive && session.focusKey === key && session.openGroupId === ""
                dimmed: cut || (session.dragGroup === "" && session.dragKeys.indexOf(key) !== -1)
                mergeTarget: session.mergeKey === key

                Component.onCompleted: {
                    const next = Object.assign({}, session.tiles);
                    next[key] = tile;
                    session.tiles = next;
                }
                Component.onDestruction: {
                    if (session.tiles[key] === tile) {
                        const next = Object.assign({}, session.tiles);
                        delete next[key];
                        session.tiles = next;
                    }
                    session.finishRename(tile);
                }

                onPressed: mouse => session.tilePressed(key, mouse)
                onClicked: mouse => session.tileClicked(key, mouse)
                onDoubleClicked: mouse => session.tileDoubleClicked(key, mouse)
                onContextMenuRequested: (x, y) => session.tileContextMenu(key, x, y)
                onDragRequested: session.beginDrag(key)
                onRenameCommitted: text => {
                    session.finishRename(tile);
                    session.applyRename(key, text);
                }
                onRenameCancelled: session.finishRename(tile)

                Behavior on x {
                    Anim {}
                }

                Behavior on y {
                    Anim {}
                }
            }
        }
    }

    GroupPopup {
        id: groupPopupItem

        controller: session
        z: 100
    }

    // The probe decodes the grab into the pixmap cache, so the drag finds it ready.
    Image {
        id: dragImageProbeItem

        visible: false
        asynchronous: false
        cache: true
    }

    Item {
        id: dragSourceItem

        width: 1
        height: 1
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.MoveAction | Qt.CopyAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.onDragFinished: session.endDrag()
    }

    DragPreview {
        id: dragPreviewItem

        controller: session
        x: -width * 4
    }
}
