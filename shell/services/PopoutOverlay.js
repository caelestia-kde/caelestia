.pragma library

// Context menus have to count as overlays from the moment they open.
// Waiting for the popout content to load leaves a gap where a bar hover
// check can close a dock menu. A hover preview cannot stay above a
// fullscreen window, so that close looks like the right-click did nothing.
function isContextName(name) {
    if (!name)
        return false;
    if (String(name).endsWith("context"))
        return true;
    return name === "trayicons" || name === "keepawakemenu" || name === "keepawakeexpiry";
}
