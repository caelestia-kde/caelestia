#include "windowsport.hpp"

#include <qjsvalue.h>
#include <qmetatype.h>

#include <algorithm>

#include "monitorsport.hpp"
#include "workspacesport.hpp"

namespace caelestia::port {

namespace {

// A JS value passed from QML to a QVariant parameter may arrive wrapped in a QJSValue.
QVariant unwrapJsValue(const QVariant& value) {
    QVariant unwrapped = value;
    if (unwrapped.metaType() == QMetaType::fromType<QJSValue>()) {
        unwrapped = unwrapped.value<QJSValue>().toVariant();
        if (unwrapped.metaType() == QMetaType::fromType<QJSValue>())
            return {};
    }
    return unwrapped;
}

} // namespace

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
    if (m_workspaces) {
        connect(m_workspaces, &WorkspacesPort::listChanged, this, [this] {
            m_backend->refreshWindows();
        });
    }
}

WindowsPort::~WindowsPort() = default;

void WindowsPort::setMinimizeGeometry(QObject* anchor, const QString& address, int x, int y, int width, int height) {
    m_backend->setMinimizeGeometry(anchor, address, x, y, width, height);
}

void WindowsPort::clearMinimizeGeometry(QObject* anchor, const QString& address) {
    m_backend->clearMinimizeGeometry(anchor, address);
}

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
    const QVariant unwrapped = unwrapJsValue(list);
    // QML marshals an empty JS/QVariantList as a valid QVariantList with isNull() == true.
    const bool isMissing = !unwrapped.isValid() || unwrapped.typeId() == QMetaType::Nullptr ||
                           (unwrapped.isNull() && unwrapped.typeId() != QMetaType::QVariantList);
    QVariantList source;
    if (isMissing)
        source = windowList();
    else if (unwrapped.typeId() == QMetaType::QVariantList)
        source = unwrapped.toList();
    const QVariant target = unwrapJsValue(wsTarget);
    const bool hasTarget =
        target.isValid() && !target.isNull() && (target.typeId() != QMetaType::QString || !target.toString().isEmpty());
    const int monitorCount = m_monitors ? m_monitors->count() : 0;
    QVariantList filtered;
    for (const QVariant& value : source) {
        const QVariantMap window = value.toMap();
        if (hasTarget && !isWindowOnWorkspaceMap(window, target, includeAllWorkspaces))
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
    const auto wordChar = [](QChar c) {
        return (c >= QLatin1Char('a') && c <= QLatin1Char('z')) || (c >= QLatin1Char('0') && c <= QLatin1Char('9'));
    };
    qsizetype from = 0;
    while (from <= haystack.size() - needle.size()) {
        const qsizetype at = haystack.indexOf(needle, from);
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
    const QVariant unwrapped = unwrapJsValue(names);

    QStringList out;
    if (unwrapped.typeId() == QMetaType::QStringList) {
        out = unwrapped.toStringList();
    } else if (unwrapped.typeId() == QMetaType::QVariantList) {
        for (const QVariant& value : unwrapped.toList()) {
            const QString text = value.toString();
            if (!text.isEmpty())
                out.append(text);
        }
    } else if (unwrapped.isValid() && !unwrapped.isNull()) {
        const QString text = unwrapped.toString();
        if (!text.isEmpty())
            out.append(text);
    }
    return out;
}

// NOLINTNEXTLINE(readability-convert-member-functions-to-static): QML invokable on the port instance
bool WindowsPort::classNamesApp(const QString& cls, const QVariant& names) const {
    const QString klass = normaliseAppName(cls);
    if (klass.isEmpty())
        return false;
    const QStringList list = namesList(names);
    return std::ranges::any_of(list, [&klass](const QString& rawName) {
        const QString name = normaliseAppName(rawName);
        if (name.isEmpty())
            return false;
        if (name == klass)
            return true;
        if (isGameClass(name) || isGameClass(klass))
            return false;
        return containsAtBoundary(name, klass) || containsAtBoundary(klass, name);
    });
}

bool WindowsPort::windowMatchesApp(const QVariant& win, const QVariant& names) const {
    return classNamesApp(win.toMap().value(QStringLiteral("class")).toString(), names);
}

// NOLINTNEXTLINE(readability-convert-member-functions-to-static): QML invokable on the port instance
bool WindowsPort::isXwaylandVideoBridge(const QVariant& win) const {
    return win.toMap()
        .value(QStringLiteral("class"))
        .toString()
        .toLower()
        .contains(QStringLiteral("xwaylandvideobridge"));
}

QStringList WindowsPort::windowNames(const QVariantMap& window) {
    QStringList names;
    const QString cls = window.value(QStringLiteral("class")).toString();
    if (!cls.isEmpty())
        names.append(cls);
    QVariant tags = window.value(QStringLiteral("tags"));
    const QVariant ipcTags = window.value(QStringLiteral("lastIpcObject")).toMap().value(QStringLiteral("tags"));
    if (ipcTags.isValid() && !ipcTags.isNull())
        tags = ipcTags;
    if (tags.isValid() && !tags.isNull())
        names.append(namesList(tags));
    return names;
}

bool WindowsPort::isIgnoredWindow(const QVariant& win, const QVariant& ignoredTags) const {
    if (!win.isValid() || win.isNull())
        return true;
    const QVariantMap window = win.toMap();
    if (window.isEmpty() || isXwaylandVideoBridge(window))
        return true;
    const QString cls = window.value(QStringLiteral("class")).toString();
    if (cls == QStringLiteral("quickshell") || cls == QStringLiteral("plasmashell"))
        return true;
    const QStringList ignored = namesList(ignoredTags);
    if (ignored.isEmpty())
        return false;
    const QStringList names = windowNames(window);
    return std::ranges::any_of(names, [&ignored](const QString& raw) {
        QString name = raw;
        if (name.endsWith(QLatin1Char('*')))
            name.chop(1);
        return ignored.contains(name);
    });
}

QVariant WindowsPort::openedApp(const QString& screenName) const {
    if (m_workspaces && m_workspaces->showingDesktop())
        return {};

    const int screenWsId = m_workspaces ? m_workspaces->activeWorkspaceFor(screenName) : 1;
    const auto onScreen = [&screenName](const QVariantMap& win) {
        if (screenName.isEmpty())
            return true;
        const QString output = win.value(QStringLiteral("output")).toString();
        return output.isEmpty() || output == screenName;
    };

    QVariantMap active = activeWindow();
    if (!active.value(QStringLiteral("address")).toString().isEmpty() &&
        !active.value(QStringLiteral("minimized")).toBool() && onScreen(active) &&
        isWindowOnWorkspaceMap(active, screenWsId, true)) {
        return active;
    }

    const QVariantList wins = windowList();
    const QVariantMap last = lastActiveWindow();
    const QString lastAddress = last.value(QStringLiteral("address")).toString();
    if (!lastAddress.isEmpty()) {
        for (const QVariant& value : wins) {
            QVariantMap win = value.toMap();
            if (win.value(QStringLiteral("address")).toString() == lastAddress &&
                !win.value(QStringLiteral("minimized")).toBool() && onScreen(win) &&
                isWindowOnWorkspaceMap(win, screenWsId, true)) {
                return win;
            }
        }
    }

    for (const QVariant& value : wins) {
        QVariantMap win = value.toMap();
        if (win.value(QStringLiteral("minimized")).toBool())
            continue;
        if (!onScreen(win) || !isWindowOnWorkspaceMap(win, screenWsId, true))
            continue;
        return win;
    }
    return {};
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

    return std::ranges::any_of(wins, [&](const QVariant& value) {
        const QVariantMap win = value.toMap();
        if (win.value(QStringLiteral("minimized")).toBool())
            return false;
        const int winWsId = workspaceId(win);
        if (screenWsId != -1 && winWsId != -1 && winWsId != screenWsId)
            return false;
        if (applyFocusedOnly && win.value(QStringLiteral("address")).toString() != activeAddr)
            return false;
        const qreal winX = win.value(QStringLiteral("x")).toReal();
        const qreal winY = win.value(QStringLiteral("y")).toReal();
        const qreal winW = win.value(QStringLiteral("width")).toReal();
        const qreal winH = win.value(QStringLiteral("height")).toReal();
        return winX < x + width && winX + winW > x && winY < y + height && winY + winH > y;
    });
}

bool WindowsPort::windowHidesDesktopWidgets(const QString& screenName, bool hideOnAll) const {
    const QVariantList wins = windowList();
    const auto isMaximizedOnWs = [this](const QVariantMap& win, const QString& outName) {
        if (win.value(QStringLiteral("minimized")).toBool() ||
            (!win.value(QStringLiteral("maximized")).toBool() && !win.value(QStringLiteral("fullscreen")).toBool()))
            return false;
        const int winWs = workspaceId(win);
        const int activeWs = m_workspaces ? m_workspaces->activeWorkspaceFor(outName) : 1;
        return activeWs == -1 || winWs == -1 || winWs == activeWs;
    };

    if (hideOnAll) {
        return std::ranges::any_of(wins, [&](const QVariant& value) {
            const QVariantMap win = value.toMap();
            const QString output = win.value(QStringLiteral("output")).toString();
            return isMaximizedOnWs(win, output.isEmpty() ? screenName : output);
        });
    }
    return std::ranges::any_of(wins, [&](const QVariant& value) {
        const QVariantMap win = value.toMap();
        const QString output = win.value(QStringLiteral("output")).toString();
        return (screenName.isEmpty() || output == screenName) && isMaximizedOnWs(win, screenName);
    });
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

void WindowsPort::requestMove(const QString& address) {
    m_backend->requestMove(address);
}

void WindowsPort::requestResize(const QString& address) {
    m_backend->requestResize(address);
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
