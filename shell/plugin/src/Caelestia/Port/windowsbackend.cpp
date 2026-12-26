#include "windowsbackend.hpp"

#include "kwinactivewindowbridge.hpp"

namespace caelestia::port {

namespace {

bool isXwaylandVideoBridge(const QVariantMap& window) {
    return window.value(QStringLiteral("class")).toString().toLower().contains(QStringLiteral("xwaylandvideobridge"));
}

QVariantList excludeXwaylandVideoBridge(const QVariantList& windows) {
    QVariantList out;
    out.reserve(windows.size());
    for (const QVariant& value : windows) {
        if (isXwaylandVideoBridge(value.toMap()))
            continue;
        out.append(value);
    }
    return out;
}

} // namespace

KwinWindowsBackend::KwinWindowsBackend(QObject* parent)
    : WindowsBackend(parent) {}

KwinWindowsBackend::~KwinWindowsBackend() = default;

caelestia::services::KWinActiveWindowBridge* KwinWindowsBackend::bridge() {
    if (m_bridge)
        return m_bridge;

    m_bridge = caelestia::services::KWinActiveWindowBridge::instance();
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::activeWindowChanged, this, [this]() {
        notifyActiveWindowChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::lastActiveWindowChanged, this, [this]() {
        notifyLastActiveWindowChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::windowListChanged, this, [this]() {
        notifyWindowListChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::pendingFocusAddressChanged, this, [this]() {
        notifyPendingFocusAddressChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::highlightedAddressChanged, this, [this]() {
        notifyHighlightedAddressChanged();
    });
    return m_bridge;
}

QVariantMap KwinWindowsBackend::activeWindow() {
    const QVariantMap window = bridge()->activeWindow();
    return isXwaylandVideoBridge(window) ? QVariantMap{} : window;
}

QVariantMap KwinWindowsBackend::lastActiveWindow() {
    const QVariantMap window = bridge()->lastActiveWindow();
    return isXwaylandVideoBridge(window) ? QVariantMap{} : window;
}

QVariantList KwinWindowsBackend::windowList() {
    return excludeXwaylandVideoBridge(bridge()->windowList());
}

QString KwinWindowsBackend::pendingFocusAddress() {
    return bridge()->pendingFocusAddress();
}

QString KwinWindowsBackend::highlightedAddress() {
    return bridge()->highlightedAddress();
}

QVariantList KwinWindowsBackend::windowsForWorkspace(const QVariant& workspace, bool includeAll) {
    return excludeXwaylandVideoBridge(bridge()->windowsForWorkspace(workspace, includeAll));
}

void KwinWindowsBackend::focusWindow(const QString& address) {
    bridge()->focusWindow(address);
}

void KwinWindowsBackend::closeWindow(const QString& address) {
    bridge()->closeWindow(address);
}

void KwinWindowsBackend::minimizeWindow(const QString& address) {
    bridge()->minimizeWindow(address);
}

void KwinWindowsBackend::maximizeWindow(const QString& address, bool horz, bool vert) {
    bridge()->maximizeWindow(address, horz, vert);
}

void KwinWindowsBackend::raiseWindow(const QString& address) {
    bridge()->raiseWindow(address);
}

void KwinWindowsBackend::setWindowProperty(const QString& address, const QString& property, bool enable) {
    bridge()->setWindowProperty(address, property, enable);
}

void KwinWindowsBackend::setWindowDesktop(const QString& address, int desktopId) {
    bridge()->setWindowDesktop(address, desktopId);
}

void KwinWindowsBackend::sendToOutput(const QString& address, const QString& outputName) {
    bridge()->sendToOutput(address, outputName);
}

void KwinWindowsBackend::setFullscreen(const QString& address, bool fullscreen) {
    bridge()->setFullscreen(address, fullscreen);
}

void KwinWindowsBackend::setMaximized(const QString& address, bool maximized) {
    bridge()->setMaximized(address, maximized);
}

void KwinWindowsBackend::highlightWindow(const QString& address) {
    bridge()->highlightWindow(address);
}

void KwinWindowsBackend::clearHighlight() {
    bridge()->clearHighlight();
}

void KwinWindowsBackend::showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId) {
    bridge()->showAppMenu(service, objectPath, x, y, actionId);
}

void KwinWindowsBackend::refreshWindows() {
    bridge()->refreshWindows();
}

} // namespace caelestia::port
