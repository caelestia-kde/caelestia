.pragma library

function windowsOf(tile) {
    const tops = tile && tile.toplevels ? tile.toplevels : [];
    const out = [];
    for (let i = 0; i < tops.length; i++) {
        if (tops[i] && tops[i].address)
            out.push(tops[i]);
    }
    return out;
}

function windowByAddress(windows, address) {
    const addr = String(address || "");
    if (!addr)
        return null;
    const list = windows || [];
    for (let i = 0; i < list.length; i++) {
        if (list[i] && String(list[i].address) === addr)
            return list[i];
    }
    return null;
}

// An available live window list is authoritative, even when it is empty or
// no longer contains the window: a window missing from it has closed. The
// tile snapshot is only used while live state is unavailable.
function hasLiveWindows(liveWindows) {
    return liveWindows !== null && liveWindows !== undefined;
}

function liveWindow(tile, address, liveWindows) {
    if (hasLiveWindows(liveWindows))
        return windowByAddress(liveWindows, address);
    return windowByAddress(windowsOf(tile), address);
}

// The tile's windows as the menu should offer them, with closed windows
// dropped and the rest replaced by their live state.
function liveWindowsOf(tile, liveWindows) {
    const tops = windowsOf(tile);
    if (!hasLiveWindows(liveWindows))
        return tops;
    const out = [];
    for (let i = 0; i < tops.length; i++) {
        const live = windowByAddress(liveWindows, tops[i].address);
        if (live)
            out.push(live);
    }
    return out;
}

function preferredWindow(tile, address, liveWindows) {
    if (address)
        return liveWindow(tile, address, liveWindows);

    const tops = liveWindowsOf(tile, liveWindows);
    for (let i = 0; i < tops.length; i++) {
        if (tops[i].focused)
            return tops[i];
    }
    if (tops.length === 1)
        return tops[0];
    return null;
}

function isGrouped(tile, liveWindows) {
    return liveWindowsOf(tile, liveWindows).length > 1;
}

function windowTitle(win, fallback) {
    const title = win && win.title ? String(win.title) : "";
    if (title)
        return title;
    return fallback ? String(fallback) : "";
}

function desktopIdOf(win) {
    if (!win)
        return -1;
    if (win.onAllDesktops)
        return -2;
    if (win.workspace && win.workspace.id !== undefined && win.workspace.id !== null)
        return Number(win.workspace.id);
    return -1;
}

function outputOf(win) {
    if (!win)
        return "";
    return String(win.output || win.monitor || "");
}

function desktopEntries(workspaces, win) {
    const currentId = desktopIdOf(win);
    const onAll = Boolean(win && (win.onAllDesktops || currentId === -2));
    const entries = [];
    const list = workspaces || [];
    for (let i = 0; i < list.length; i++) {
        const ws = list[i] || {};
        const id = Number(ws.index);
        entries.push({
            id: id,
            name: ws.name ? String(ws.name) : String(id),
            current: !onAll && currentId === id
        });
    }
    entries.push({
        id: -2,
        name: "",
        current: onAll
    });
    return entries;
}

function screenEntries(monitors, win) {
    const current = outputOf(win);
    const entries = [];
    const list = monitors || [];
    for (let i = 0; i < list.length; i++) {
        const monitor = list[i] || {};
        const name = String(monitor.name || "");
        if (!name)
            continue;
        entries.push({
            name: name,
            current: name === current
        });
    }
    return entries;
}
