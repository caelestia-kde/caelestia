#include "windowsport.hpp"

#include <QMetaType>

#include "monitorsport.hpp"
#include "workspacesport.hpp"

namespace caelestia::port {

WindowsPort::WindowsPort(
    std::unique_ptr<WindowsBackend> backend, WorkspacesPort* workspaces, MonitorsPort* monitors, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(backend))
    , m_workspaces(workspaces)
    , m_monitors(monitors) {
    connect(m_backend.get(), &WindowsBackend::activeWindowChanged, this, &WindowsPort::activeWindowChanged);
    connect(m_backend.get(), &WindowsBackend::lastActiveWindowChanged, this, &WindowsPort::lastActiveWindowChanged);
    connect(m_backend.get(), &WindowsBackend::windowListChanged, this, &WindowsPort::windowListChanged);
    connect(
        m_backend.get(), &WindowsBackend::pendingFocusAddressChanged, this, &WindowsPort::pendingFocusAddressChanged);
    connect(m_backend.get(), &WindowsBackend::highlightedAddressChanged, this, &WindowsPort::highlightedAddressChanged);
}

WindowsPort::~WindowsPort() = default;

QVariantMap WindowsPort::activeWindow() const {
    return m_backend->activeWindow();
}

QVariantMap WindowsPort::lastActiveWindow() const {
    return m_backend->lastActiveWindow();
}

QVariantList WindowsPort::windowList() const {
    return m_backend->windowList();
}

QString WindowsPort::pendingFocusAddress() const {
    return m_backend->pendingFocusAddress();
}

QString WindowsPort::highlightedAddress() const {
    return m_backend->highlightedAddress();
}

QVariantList WindowsPort::windowsForWorkspace(const QVariant& workspace, bool includeAll) const {
    return m_backend->windowsForWorkspace(workspace, includeAll);
}

bool WindowsPort::isNumeric(const QVariant& value) {
    switch (value.typeId()) {
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Double:
        return true;
    default:
        return false;
    }
}

int WindowsPort::workspaceId(const QVariantMap& win) {
    const QVariantMap ws = win.value(QStringLiteral("workspace")).toMap();
    if (!ws.contains(QStringLiteral("id")))
        return -1;
    bool ok = false;
    const int id = ws.value(QStringLiteral("id")).toInt(&ok);
    return ok ? id : -1;
}

bool WindowsPort::isWindowOnWorkspaceMap(const QVariantMap& win, const QVariant& wsTarget, bool includeAll) const {
    int wsId = -1;
    QString wsUuid;
    const QVariant ws = win.value(QStringLiteral("workspace"));
    if (ws.isValid() && !ws.isNull()) {
        if (ws.typeId() == QMetaType::QVariantMap) {
            const QVariantMap map = ws.toMap();
            wsId = map.value(QStringLiteral("id"), -1).toInt();
            wsUuid = map.value(QStringLiteral("uuid")).toString();
        } else if (isNumeric(ws)) {
            wsId = ws.toInt();
        } else if (ws.typeId() == QMetaType::QString) {
            wsUuid = ws.toString();
        }
    }
    if (wsUuid.isEmpty())
        wsUuid = win.value(QStringLiteral("workspaceUuid")).toString();

    if (wsId <= 0 && !wsUuid.isEmpty() && m_workspaces) {
        const int resolved = m_workspaces->indexForId(wsUuid);
        if (resolved > 0)
            wsId = resolved;
    }

    if (wsId <= 0 && wsUuid.isEmpty())
        return includeAll;

    if (isNumeric(wsTarget)) {
        const int targetId = wsTarget.toInt();
        if (targetId > 0)
            return wsId == targetId ||
                   (!wsUuid.isEmpty() && m_workspaces && wsUuid == m_workspaces->uuidForIndex(targetId));
    } else if (wsTarget.typeId() == QMetaType::QString) {
        const QString targetUuid = wsTarget.toString();
        if (!targetUuid.isEmpty()) {
            return wsUuid == targetUuid || (wsId > 0 && m_workspaces && wsId == m_workspaces->indexForId(targetUuid));
        }
    }
    return true;
}

bool WindowsPort::isWindowOnWorkspace(const QVariant& win, const QVariant& wsTarget, bool includeAll) const {
    if (!win.isValid() || win.isNull())
        return false;
    const QVariantMap window = win.toMap();
    if (window.isEmpty())
        return false;
    return isWindowOnWorkspaceMap(window, wsTarget, includeAll);
}

QVariantList WindowsPort::filterWindows(
    const QVariant& list, const QVariant& wsTarget, const QString& screenName, bool includeAllWorkspaces) const {
    const QVariantList source = list.isValid() ? list.toList() : windowList();
    const bool hasTarget = wsTarget.isValid() && !wsTarget.isNull() &&
                           !(wsTarget.typeId() == QMetaType::QString && wsTarget.toString().isEmpty());
    const int monitorCount = m_monitors ? m_monitors->count() : 0;
    QVariantList filtered;
    for (const QVariant& value : source) {
        const QVariantMap window = value.toMap();
        if (hasTarget && !isWindowOnWorkspaceMap(window, wsTarget, includeAllWorkspaces))
            continue;
        if (!screenName.isEmpty() && monitorCount > 1) {
            QString output = window.value(QStringLiteral("output")).toString();
            if (output.isEmpty())
                output = window.value(QStringLiteral("monitor")).toString();
            if (!output.isEmpty() && output != screenName)
                continue;
        }
        filtered.append(value);
    }
    return filtered;
}

QString WindowsPort::normaliseAppName(QString name) {
    name = name.toLower();
    if (name.endsWith(QStringLiteral(".desktop")))
        name.chop(8);
    return name;
}

bool WindowsPort::isGameClass(const QString& name) {
    return name.startsWith(QStringLiteral("steam_app_")) || name == QStringLiteral("steam_proton");
}

bool WindowsPort::containsAtBoundary(const QString& haystack, const QString& needle) {
    if (needle.isEmpty())
        return false;
    auto wordChar = [](QChar c) {
        return (c >= QLatin1Char('a') && c <= QLatin1Char('z')) || (c >= QLatin1Char('0') && c <= QLatin1Char('9'));
    };
    int from = 0;
    while (from <= haystack.size() - needle.size()) {
        const int at = haystack.indexOf(needle, from);
        if (at < 0)
            return false;
        const QChar before = at > 0 ? haystack.at(at - 1) : QChar();
        const QChar after = at + needle.size() < haystack.size() ? haystack.at(at + needle.size()) : QChar();
        if (!wordChar(before) && !wordChar(after))
            return true;
        from = at + 1;
    }
    return false;
}

QStringList WindowsPort::namesList(const QVariant& names) {
    QStringList out;
    if (names.typeId() == QMetaType::QStringList) {
        out = names.toStringList();
    } else if (names.typeId() == QMetaType::QVariantList) {
        for (const QVariant& value : names.toList())
            out.append(value.toString());
    } else if (names.isValid() && !names.isNull()) {
        out.append(names.toString());
    }
    return out;
}

bool WindowsPort::classNamesApp(const QString& cls, const QVariant& names) const {
    const QString klass = normaliseAppName(cls);
    if (klass.isEmpty())
        return false;
    const QStringList list = namesList(names);
    for (const QString& rawName : list) {
        const QString name = normaliseAppName(rawName);
        if (name.isEmpty())
            continue;
        if (name == klass)
            return true;
        if (isGameClass(name) || isGameClass(klass))
            continue;
        if (containsAtBoundary(name, klass) || containsAtBoundary(klass, name))
            return true;
    }
    return false;
}

bool WindowsPort::windowMatchesApp(const QVariant& win, const QVariant& names) const {
    return classNamesApp(win.toMap().value(QStringLiteral("class")).toString(), names);
}

bool WindowsPort::isXwaylandVideoBridge(const QVariant& win) const {
    return win.toMap()
        .value(QStringLiteral("class"))
        .toString()
        .toLower()
        .contains(QStringLiteral("xwaylandvideobridge"));
}

bool WindowsPort::isIgnoredWindow(const QVariant& win, const QVariant& ignoredTags) const {
    if (!win.isValid() || win.isNull())
        return true;
    const QVariantMap window = win.toMap();
    if (window.isEmpty())
        return true;
    if (isXwaylandVideoBridge(window))
        return true;
    const QString cls = window.value(QStringLiteral("class")).toString();
    if (cls == QStringLiteral("quickshell") || cls == QStringLiteral("plasmashell"))
        return true;

    QStringList ignored;
    if (ignoredTags.typeId() == QMetaType::QStringList) {
        ignored = ignoredTags.toStringList();
    } else if (ignoredTags.typeId() == QMetaType::QVariantList) {
        for (const QVariant& value : ignoredTags.toList())
            ignored.append(value.toString());
    }
    if (ignored.isEmpty())
        return false;

    QStringList names;
    if (!cls.isEmpty())
        names.append(cls);
    QVariant tags = window.value(QStringLiteral("tags"));
    const QVariantMap lastIpc = window.value(QStringLiteral("lastIpcObject")).toMap();
    if (lastIpc.contains(QStringLiteral("tags")))
        tags = lastIpc.value(QStringLiteral("tags"));
    if (tags.isValid() && !tags.isNull()) {
        if (tags.typeId() == QMetaType::QVariantList) {
            for (const QVariant& value : tags.toList())
                names.append(value.toString());
        } else {
            names.append(tags.toString());
        }
    }
    for (const QString& raw : names) {
        QString name = raw;
        if (name.endsWith(QLatin1Char('*')))
            name.chop(1);
        if (ignored.contains(name))
            return true;
    }
    return false;
}

QVariant WindowsPort::openedApp(const QString& screenName) const {
    if (m_workspaces && m_workspaces->showingDesktop())
        return QVariant();

    const int screenWsId = m_workspaces ? m_workspaces->activeWorkspaceFor(screenName) : 1;
    auto onScreen = [&screenName](const QVariantMap& win) {
        if (screenName.isEmpty())
            return true;
        const QString output = win.value(QStringLiteral("output")).toString();
        return output.isEmpty() || output == screenName;
    };

    const QVariantMap active = activeWindow();
    if (!active.value(QStringLiteral("address")).toString().isEmpty() &&
        !active.value(QStringLiteral("minimized")).toBool() && onScreen(active) &&
        isWindowOnWorkspaceMap(active, screenWsId, true)) {
        return active;
    }

    const QVariantMap last = lastActiveWindow();
    const QString lastAddress = last.value(QStringLiteral("address")).toString();
    if (!lastAddress.isEmpty()) {
        for (const QVariant& value : windowList()) {
            const QVariantMap win = value.toMap();
            if (win.value(QStringLiteral("address")).toString() == lastAddress &&
                !win.value(QStringLiteral("minimized")).toBool() && onScreen(win) &&
                isWindowOnWorkspaceMap(win, screenWsId, true)) {
                return win;
            }
        }
    }

    for (const QVariant& value : windowList()) {
        const QVariantMap win = value.toMap();
        if (win.value(QStringLiteral("minimized")).toBool())
            continue;
        if (!onScreen(win) || !isWindowOnWorkspaceMap(win, screenWsId, true))
            continue;
        return win;
    }
    return QVariant();
}

bool WindowsPort::hasWindowOverlapping(
    const QString& screenName, qreal x, qreal y, qreal width, qreal height, bool focusedOnly) const {
    const QVariantList wins = windowList();
    const QVariantMap activeWin = activeWindow();
    const QString activeAddr = activeWin.value(QStringLiteral("address")).toString();
    const int screenWsId = m_workspaces ? m_workspaces->activeWorkspaceFor(screenName) : 1;
    const int activeWinWsId = workspaceId(activeWin);
    const bool activeOnThisWs = activeWinWsId == -1 || screenWsId == -1 || activeWinWsId == screenWsId;
    const bool isActiveScreen = !screenName.isEmpty() && !activeWin.isEmpty() &&
                                activeWin.value(QStringLiteral("output")).toString() == screenName && activeOnThisWs;
    const bool applyFocusedOnly = focusedOnly && isActiveScreen && !activeAddr.isEmpty();

    for (const QVariant& value : wins) {
        const QVariantMap win = value.toMap();
        if (win.value(QStringLiteral("minimized")).toBool())
            continue;
        const int winWsId = workspaceId(win);
        if (screenWsId != -1 && winWsId != -1 && winWsId != screenWsId)
            continue;
        if (applyFocusedOnly && win.value(QStringLiteral("address")).toString() != activeAddr)
            continue;
        const qreal winX = win.value(QStringLiteral("x")).toReal();
        const qreal winY = win.value(QStringLiteral("y")).toReal();
        const qreal winW = win.value(QStringLiteral("width")).toReal();
        const qreal winH = win.value(QStringLiteral("height")).toReal();
        if (winX < x + width && winX + winW > x && winY < y + height && winY + winH > y)
            return true;
    }
    return false;
}

bool WindowsPort::windowHidesDesktopWidgets(const QString& screenName, bool hideOnAll) const {
    const QVariantList wins = windowList();
    auto isMaximizedOnWs = [this](const QVariantMap& win, const QString& outName) {
        if (win.value(QStringLiteral("minimized")).toBool() ||
            (!win.value(QStringLiteral("maximized")).toBool() && !win.value(QStringLiteral("fullscreen")).toBool()))
            return false;
        const int winWs = workspaceId(win);
        const int activeWs = m_workspaces ? m_workspaces->activeWorkspaceFor(outName) : 1;
        return activeWs == -1 || winWs == -1 || winWs == activeWs;
    };

    if (hideOnAll) {
        for (const QVariant& value : wins) {
            const QVariantMap win = value.toMap();
            const QString output = win.value(QStringLiteral("output")).toString();
            if (isMaximizedOnWs(win, output.isEmpty() ? screenName : output))
                return true;
        }
        return false;
    }
    for (const QVariant& value : wins) {
        const QVariantMap win = value.toMap();
        const QString output = win.value(QStringLiteral("output")).toString();
        if ((screenName.isEmpty() || output == screenName) && isMaximizedOnWs(win, screenName))
            return true;
    }
    return false;
}

void WindowsPort::focusWindow(const QString& address) {
    m_backend->focusWindow(address);
}

void WindowsPort::closeWindow(const QString& address) {
    m_backend->closeWindow(address);
}

void WindowsPort::minimizeWindow(const QString& address) {
    m_backend->minimizeWindow(address);
}

void WindowsPort::maximizeWindow(const QString& address, bool horz, bool vert) {
    m_backend->maximizeWindow(address, horz, vert);
}

void WindowsPort::raiseWindow(const QString& address) {
    m_backend->raiseWindow(address);
}

void WindowsPort::setWindowProperty(const QString& address, const QString& property, bool enable) {
    m_backend->setWindowProperty(address, property, enable);
}

void WindowsPort::setWindowDesktop(const QString& address, int desktopId) {
    m_backend->setWindowDesktop(address, desktopId);
}

void WindowsPort::sendToOutput(const QString& address, const QString& outputName) {
    m_backend->sendToOutput(address, outputName);
}

void WindowsPort::setFullscreen(const QString& address, bool fullscreen) {
    m_backend->setFullscreen(address, fullscreen);
}

void WindowsPort::setMaximized(const QString& address, bool maximized) {
    m_backend->setMaximized(address, maximized);
}

void WindowsPort::highlightWindow(const QString& address) {
    m_backend->highlightWindow(address);
}

void WindowsPort::clearHighlight() {
    m_backend->clearHighlight();
}

void WindowsPort::showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId) {
    m_backend->showAppMenu(service, objectPath, x, y, actionId);
}

void WindowsPort::refreshWindows() {
    m_backend->refreshWindows();
}

} // namespace caelestia::port
