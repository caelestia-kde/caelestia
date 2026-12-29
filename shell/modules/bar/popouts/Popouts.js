.pragma library

// What kind of surface a popout name belongs to. The rows in Content.qml say how a popout
// loads; this says what it is, so no surface has to compare names to decide how to treat
// the open popout. A name that is not listed (a plugin widget popout, a tray menu) is none
// of these kinds.
//
// The names below are the ones Content.qml declares; a test fails if a kind names a popout
// that table does not have.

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

// The open/close state machine. A state is { hasCurrent, currentName, pinned }, and every
// transition returns the next one instead of mutating the one it is given. It lives here so
// the rules can be tested without a running shell.

function isOpen(state, name) {
    return state.hasCurrent && state.currentName === name;
}

// Opening a popout pins it only when asked. A hover that reports the popout that is already
// open keeps the pin a click gave it; a new name gives up the old pin.
function open(state, name, pinned) {
    const reopening = isOpen(state, name);
    return {
        hasCurrent: true,
        currentName: name,
        pinned: reopening && !pinned ? state.pinned : pinned
    };
}

// Closing leaves the name in place: the page that is fading out is still the named one.
function close(state) {
    return {
        hasCurrent: false,
        currentName: state.currentName,
        pinned: false
    };
}

// Paging the open popout to another name keeps it open and keeps its anchor. Like any name
// change, it gives up the pin.
function show(state, name) {
    return {
        hasCurrent: state.hasCurrent,
        currentName: name,
        pinned: state.currentName === name ? state.pinned : false
    };
}
