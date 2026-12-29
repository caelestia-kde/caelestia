.pragma library

// What kind of surface a popout name belongs to. The rows in Content.qml say how a popout
// loads; this says what it is, so no surface has to compare names to decide how to treat
// the open popout. A name that is not listed (a plugin widget popout, a tray menu) is none
// of these kinds.

// Previews that hug the dock and never push panels around.
var DOCK_HUGGING = ["dockhover", "greeter", "activewindow", "appmenu", "github"];

// Popouts opened from the floating dock panel, kept alive while the pointer is over it.
var OVER_DOCK_PANEL = ["osiconcontext", "dockcontext", "dockbgcontext", "dockhover"];

// Context menus a dock tile or the dock's background opens.
var DOCK_MENU = ["dockcontext", "dockbgcontext", "osiconcontext"];

function holds(list, name) {
    return list.indexOf(name) !== -1;
}

function isDockHugging(name) {
    return holds(DOCK_HUGGING, name);
}

function isOverDockPanel(name) {
    return holds(OVER_DOCK_PANEL, name);
}

function isDockMenu(name) {
    return holds(DOCK_MENU, name);
}
