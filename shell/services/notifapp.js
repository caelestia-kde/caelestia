.pragma library

// Lookup candidates for the sender of a notification. Paths and URLs are skipped
// because they come from icons or attachments, not application identities.
function candidates(desktopEntry, desktopHint, appIcon, appName) {
    var names = [];

    function push(value) {
        var text = String(value ?? "").trim();
        if (text.length < 2 || text.includes("/") || text.startsWith("file:"))
            return;

        var variants = [text, text.replace(/\s+/g, "-"), text.replace(/\s+/g, "."), text.replace(/\s+/g, "")];
        for (var i = 0; i < variants.length; ++i) {
            var lowered = variants[i].toLowerCase();
            if (lowered.length >= 2 && !names.includes(lowered))
                names.push(lowered);
        }
    }

    push(desktopEntry);
    push(desktopHint);
    push(appIcon);
    push(appName);
    return names;
}

function entryMatches(entry, names, classNamesApp) {
    var identities = [entry.id, entry.startupClass ?? "", entry.name ?? ""];
    for (var i = 0; i < identities.length; ++i) {
        var identity = identities[i];
        if (!identity)
            continue;
        for (var j = 0; j < names.length; ++j) {
            if (classNamesApp(identity, [names[j]]))
                return true;
        }
    }
    return false;
}

function findEntry(names, heuristicLookup, applications, classNamesApp) {
    for (var i = 0; i < names.length; ++i) {
        var found = heuristicLookup(names[i]);
        if (found)
            return found;
    }
    for (var j = 0; j < applications.length; ++j) {
        var entry = applications[j];
        if (entry && entryMatches(entry, names, classNamesApp))
            return entry;
    }
    return null;
}

function matchingWindows(windows, names, entry, classNamesApp, pid) {
    var all = names.slice();
    if (entry)
        all.push(entry.id ?? "", entry.startupClass ?? "", entry.name ?? "");
    if (!windows || all.length === 0)
        return [];
    var classMatches = windows.filter(function (w) {
        return w && classNamesApp(w.class ?? "", all);
    });
    // Prefer the sender's PID when it matches a class hit, but fall back to
    // classMatches when the sender is a helper, portal, or notify-send PID.
    var senderPid = Number(pid) || 0;
    if (senderPid > 0) {
        var pidMatches = classMatches.filter(function (w) {
            return (Number(w.pid) || 0) === senderPid;
        });
        if (pidMatches.length > 0)
            return pidMatches;
    }
    return classMatches;
}

// Electron's libnotify backend tags notifications with the sender PID.
// Chromium usually omits it, so a missing hint is normal.
function senderPid(hints) {
    if (!hints || typeof hints !== "object")
        return 0;
    var candidates = [hints["sender-pid"], hints.sender_pid];
    for (var i = 0; i < candidates.length; ++i) {
        var raw = candidates[i];
        var pid = 0;
        if (typeof raw === "number")
            pid = raw;
        else if (typeof raw === "string" && /^\d+$/.test(raw.trim()))
            pid = Number(raw.trim());
        else
            continue;
        if (Number.isInteger(pid) && pid > 0)
            return pid;
    }
    return 0;
}

// Keep only small, restart-safe hints in history and lockscreen IPC. Raw hints
// can carry megabyte image-data buffers, non-JSON values, or sender-pid values
// that go stale across restarts and break window matching.
function persistableHints(hints) {
    var out = {};
    if (!hints || typeof hints !== "object")
        return out;
    if (typeof hints["desktop-entry"] === "string" && hints["desktop-entry"].length > 0)
        out["desktop-entry"] = hints["desktop-entry"];
    if (typeof hints.value === "number" && Number.isFinite(hints.value))
        out.value = hints.value;
    return out;
}

function actionList(actions) {
    if (!actions)
        return [];
    return Array.from(actions);
}

// The default action is the body click, not a button. Chromium labels it
// "Activate", which would otherwise show up as a duplicate control.
function visibleActions(actions) {
    return actionList(actions).filter(function (a) {
        return a && a.identifier !== "default";
    });
}

function chooseWindow(windows, activeAddress) {
    if (!windows || windows.length === 0)
        return null;

    var active = String(activeAddress ?? "");
    return windows.find(function (w) {
        return !w.minimized && (w.focused || String(w.address ?? "") === active);
    }) ?? windows.find(function (w) {
        return !w.minimized;
    }) ?? windows[0];
}

var BLOCKED_APPS = ["notify-send", "screenshot", "color picker"];

function isBlockedSender(appName, desktopEntry) {
    var lower = String(appName ?? "").toLowerCase();
    if (lower.startsWith("caelestia") || BLOCKED_APPS.indexOf(lower) !== -1)
        return true;
    return String(desktopEntry ?? "").toLowerCase().startsWith("caelestia");
}

function isBlockedEntry(entry) {
    return !entry || isShellEntry(entry);
}

function isShellEntry(entry) {
    return !!entry && String(entry.id ?? "").includes("caelestia-shell");
}

function primaryAction(actions) {
    var list = actionList(actions).filter(Boolean);
    return list.find(function (a) {
        return a.identifier === "default";
    }) ?? list.find(function (a) {
        return a.identifier === "open";
    }) ?? list.find(function (a) {
        return a.identifier === "run";
    }) ?? (list.length === 1 ? list[0] : null);
}

function opensApp(action) {
    if (!action)
        return false;
    return action.identifier === "default" || action.identifier === "open" || action.identifier === "run";
}
