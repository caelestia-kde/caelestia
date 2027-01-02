#pragma once

#include <QtGlobal>

namespace caelestia::services {

// org_kde_plasma_window.send_to_output was added in protocol version 15.
inline constexpr quint32 kSendToOutputMinVersion = 15;

// A screen move is a single window-specific request. It is only sent when the
// requested window exists, the target screen resolved to a wl_output, and the
// window's protocol version supports the request. There is no fallback that
// activates a window and presses a global shortcut.
inline bool canSendWindowToOutput(bool windowFound, bool outputResolved, quint32 version) {
    return windowFound && outputResolved && version >= kSendToOutputMinVersion;
}

// Plasma reports a window that is on every desktop with an empty desktop
// list. A window explicitly assigned to every current desktop is not pinned:
// it will not follow a desktop that is created later. An empty list also
// appears before the compositor has published any virtual desktops, and
// before the window has received its initial state, so those cases are
// unknown rather than "all desktops".
inline bool windowIsOnAllDesktops(
    bool hasInitialState, bool workspaceStateAvailable, bool workspacesPublished, bool assignedDesktopsEmpty) {
    if (!hasInitialState || !workspaceStateAvailable || !workspacesPublished)
        return false;
    return assignedDesktopsEmpty;
}

} // namespace caelestia::services
