#pragma once

#include <QHash>
#include <QObject>
#include <QRect>
#include <QSet>
#include <QString>
#include <QVariant>
#include <QVariantList>
#include <QVariantMap>
#include <memory>

class QWindow;

namespace caelestia::services {

class KWinActiveWindowBridge;
class MinimizeGeometrySurface;

} // namespace caelestia::services

namespace caelestia::port {

/// The window-facing half of the desktop port. QML reads window state and
/// invokes window actions through this interface without touching KWin.
class WindowsBackend : public QObject {
    Q_OBJECT

public:
    explicit WindowsBackend(QObject* parent = nullptr)
        : QObject(parent) {}

    ~WindowsBackend() override = default;

    virtual QVariantMap activeWindow() = 0;
    virtual QVariantMap lastActiveWindow() = 0;
    virtual QVariantList windowList() = 0;
    virtual QString pendingFocusAddress() = 0;
    virtual QString highlightedAddress() = 0;
    virtual QVariantList windowsForWorkspace(const QVariant& workspace, bool includeAll) = 0;

    virtual void focusWindow(const QString& address) = 0;
    virtual void closeWindow(const QString& address) = 0;
    virtual void minimizeWindow(const QString& address) = 0;
    virtual void maximizeWindow(const QString& address, bool horz, bool vert) = 0;
    virtual void raiseWindow(const QString& address) = 0;
    virtual void setWindowProperty(const QString& address, const QString& property, bool enable) = 0;
    virtual void setWindowDesktop(const QString& address, int desktopId) = 0;
    virtual void sendToOutput(const QString& address, const QString& outputName) = 0;
    virtual void setFullscreen(const QString& address, bool fullscreen) = 0;
    virtual void setMaximized(const QString& address, bool maximized) = 0;
    virtual void requestMove(const QString& address) = 0;
    virtual void requestResize(const QString& address) = 0;
    virtual void highlightWindow(const QString& address) = 0;
    virtual void clearHighlight() = 0;
    virtual void showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId) = 0;
    virtual void refreshWindows() = 0;
    virtual void setMinimizeGeometry(QObject* anchor, const QString& address, int x, int y, int width, int height) = 0;
    virtual void clearMinimizeGeometry(QObject* anchor, const QString& address) = 0;

signals:
    void activeWindowChanged();
    void lastActiveWindowChanged();
    void windowListChanged();
    void pendingFocusAddressChanged();
    void highlightedAddressChanged();

protected:
    void notifyActiveWindowChanged() { Q_EMIT activeWindowChanged(); }

    void notifyLastActiveWindowChanged() { Q_EMIT lastActiveWindowChanged(); }

    void notifyWindowListChanged() { Q_EMIT windowListChanged(); }

    void notifyPendingFocusAddressChanged() { Q_EMIT pendingFocusAddressChanged(); }

    void notifyHighlightedAddressChanged() { Q_EMIT highlightedAddressChanged(); }
};

/// The KDE adapter, wrapping KWinActiveWindowBridge.
class KwinWindowsBackend final : public WindowsBackend {
public:
    explicit KwinWindowsBackend(QObject* parent = nullptr);
    ~KwinWindowsBackend() override;

    QVariantMap activeWindow() override;
    QVariantMap lastActiveWindow() override;
    QVariantList windowList() override;
    QString pendingFocusAddress() override;
    QString highlightedAddress() override;
    QVariantList windowsForWorkspace(const QVariant& workspace, bool includeAll) override;

    void focusWindow(const QString& address) override;
    void closeWindow(const QString& address) override;
    void minimizeWindow(const QString& address) override;
    void maximizeWindow(const QString& address, bool horz, bool vert) override;
    void raiseWindow(const QString& address) override;
    void setWindowProperty(const QString& address, const QString& property, bool enable) override;
    void setWindowDesktop(const QString& address, int desktopId) override;
    void sendToOutput(const QString& address, const QString& outputName) override;
    void setFullscreen(const QString& address, bool fullscreen) override;
    void setMaximized(const QString& address, bool maximized) override;
    void requestMove(const QString& address) override;
    void requestResize(const QString& address) override;
    void highlightWindow(const QString& address) override;
    void clearHighlight() override;
    void showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId) override;
    void refreshWindows() override;
    void setMinimizeGeometry(QObject* anchor, const QString& address, int x, int y, int width, int height) override;
    void clearMinimizeGeometry(QObject* anchor, const QString& address) override;

private:
    caelestia::services::KWinActiveWindowBridge* bridge();
    caelestia::services::MinimizeGeometrySurface* minimizeSurface();
    void purgeSurface(quintptr surfaceKey);

    caelestia::services::KWinActiveWindowBridge* m_bridge = nullptr;
    std::unique_ptr<caelestia::services::MinimizeGeometrySurface> m_minimizeSurface;
    QHash<QString, QHash<quintptr, QRect>> m_published;
    QSet<QWindow*> m_watchedWindows;
};

} // namespace caelestia::port
