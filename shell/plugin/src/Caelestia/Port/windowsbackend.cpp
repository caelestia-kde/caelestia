#include "windowsbackend.hpp"

#include <qwindow.h>

#include "kwinactivewindowbridge.hpp"
#include "minimizegeometrysurface.hpp"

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
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::activeWindowChanged, this, [this] {
        notifyActiveWindowChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::lastActiveWindowChanged, this, [this] {
        notifyLastActiveWindowChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::windowListChanged, this, [this] {
        notifyWindowListChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::pendingFocusAddressChanged, this, [this] {
        notifyPendingFocusAddressChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::highlightedAddressChanged, this, [this] {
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

void KwinWindowsBackend::requestMove(const QString& address) {
    bridge()->requestMove(address);
}

void KwinWindowsBackend::requestResize(const QString& address) {
    bridge()->requestResize(address);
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

caelestia::services::MinimizeGeometrySurface* KwinWindowsBackend::minimizeSurface() {
    if (!m_minimizeSurface) {
        m_minimizeSurface = std::make_unique<caelestia::services::MinimizeGeometrySurface>();
        connect(m_minimizeSurface.get(), &caelestia::services::MinimizeGeometrySurface::addressLost, this,
            [this](const QString& uuid) {
                m_published.remove(uuid);
            });
    }
    return m_minimizeSurface.get();
}

void KwinWindowsBackend::purgeSurface(quintptr surfaceKey) {
    for (auto it = m_published.begin(); it != m_published.end();) {
        it->remove(surfaceKey);
        if (it->isEmpty()) {
            it = m_published.erase(it);
        } else {
            ++it;
        }
    }
}

void KwinWindowsBackend::setMinimizeGeometry(
    QObject* anchorObject, const QString& address, int x, int y, int width, int height) {
    if (address.isEmpty() || width <= 0 || height <= 0)
        return;

    auto* win = caelestia::services::MinimizeGeometrySurface::windowFor(anchorObject);
    if (!win)
        return;

    const auto surfaceKey = caelestia::services::MinimizeGeometrySurface::surfaceKey(win);
    if (!surfaceKey)
        return;

    if (!m_watchedWindows.contains(win)) {
        m_watchedWindows.insert(win);
        connect(win, &QWindow::visibleChanged, this, [this, win, surfaceKey](bool visible) {
            if (!visible) {
                m_watchedWindows.remove(win);
                win->disconnect(this);
                purgeSurface(surfaceKey);
            }
        });
        connect(win, &QObject::destroyed, this, [this, win, surfaceKey] {
            m_watchedWindows.remove(win);
            purgeSurface(surfaceKey);
        });
    }

    const auto key = caelestia::services::MinimizeGeometrySurface::normaliseAddress(address);
    const QRect rect(x, y, width, height);
    // Key by surface too: two monitors with mirrored docks can compute the
    // same rect for the same window, and the dedupe must not drop the second
    // surface's publish.
    if (m_published.value(key).value(surfaceKey) == rect)
        return;

    if (!minimizeSurface()->set(win, address, x, y, width, height))
        return;

    m_published[key].insert(surfaceKey, rect);
}

void KwinWindowsBackend::clearMinimizeGeometry(QObject* anchorObject, const QString& address) {
    if (address.isEmpty())
        return;

    const auto key = caelestia::services::MinimizeGeometrySurface::normaliseAddress(address);
    if (!m_published.contains(key))
        return;

    auto* win = caelestia::services::MinimizeGeometrySurface::windowFor(anchorObject);
    if (win) {
        minimizeSurface()->clear(win, address);
        const auto surfaceKey = caelestia::services::MinimizeGeometrySurface::surfaceKey(win);
        if (surfaceKey) {
            m_published[key].remove(surfaceKey);
            if (!m_published.value(key).isEmpty())
                return;
        }
    }
    m_published.remove(key);
}

} // namespace caelestia::port
