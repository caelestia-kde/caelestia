#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariant>
#include <QVariantList>
#include <QVariantMap>
#include <memory>

#include "windowsbackend.hpp"

namespace caelestia::port {

class WorkspacesPort;
class MonitorsPort;

/// The shell's windows noun. QML asks this object for window state, queries and
/// actions without naming a compositor or mixing window policy into callers.
class WindowsPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap activeWindow READ activeWindow NOTIFY activeWindowChanged)
    Q_PROPERTY(QVariantMap lastActiveWindow READ lastActiveWindow NOTIFY lastActiveWindowChanged)
    Q_PROPERTY(QVariantList windowList READ windowList NOTIFY windowListChanged)
    Q_PROPERTY(QString pendingFocusAddress READ pendingFocusAddress NOTIFY pendingFocusAddressChanged)
    Q_PROPERTY(QString highlightedAddress READ highlightedAddress NOTIFY highlightedAddressChanged)
    QML_ANONYMOUS

public:
    explicit WindowsPort(std::unique_ptr<WindowsBackend> backend, WorkspacesPort* workspaces, MonitorsPort* monitors,
        QObject* parent = nullptr);
    ~WindowsPort() override;

    QVariantMap activeWindow() const;
    QVariantMap lastActiveWindow() const;
    QVariantList windowList() const;
    QString pendingFocusAddress() const;
    QString highlightedAddress() const;

    Q_INVOKABLE QVariantList windowsForWorkspace(const QVariant& workspace, bool includeAll = true) const;
    Q_INVOKABLE bool isWindowOnWorkspace(const QVariant& win, const QVariant& wsTarget, bool includeAll = true) const;
    Q_INVOKABLE QVariantList filterWindows(const QVariant& list, const QVariant& wsTarget,
        const QString& screenName = QString(), bool includeAllWorkspaces = true) const;
    Q_INVOKABLE bool classNamesApp(const QString& cls, const QVariant& names) const;
    Q_INVOKABLE bool windowMatchesApp(const QVariant& win, const QVariant& names) const;
    Q_INVOKABLE bool isIgnoredWindow(const QVariant& win, const QVariant& ignoredTags = QVariant()) const;
    Q_INVOKABLE bool isXwaylandVideoBridge(const QVariant& win) const;
    Q_INVOKABLE QVariant openedApp(const QString& screenName = QString()) const;
    Q_INVOKABLE bool hasWindowOverlapping(
        const QString& screenName, qreal x, qreal y, qreal width, qreal height, bool focusedOnly) const;
    Q_INVOKABLE bool windowHidesDesktopWidgets(const QString& screenName, bool hideOnAll) const;

    Q_INVOKABLE void focusWindow(const QString& address);
    Q_INVOKABLE void closeWindow(const QString& address);
    Q_INVOKABLE void minimizeWindow(const QString& address);
    Q_INVOKABLE void maximizeWindow(const QString& address, bool horz = true, bool vert = true);
    Q_INVOKABLE void raiseWindow(const QString& address);
    Q_INVOKABLE void setWindowProperty(const QString& address, const QString& property, bool enable);
    Q_INVOKABLE void setWindowDesktop(const QString& address, int desktopId);
    Q_INVOKABLE void sendToOutput(const QString& address, const QString& outputName);
    Q_INVOKABLE void setFullscreen(const QString& address, bool fullscreen);
    Q_INVOKABLE void setMaximized(const QString& address, bool maximized);
    Q_INVOKABLE void requestMove(const QString& address);
    Q_INVOKABLE void requestResize(const QString& address);
    Q_INVOKABLE void highlightWindow(const QString& address);
    Q_INVOKABLE void clearHighlight();
    Q_INVOKABLE void showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId = 0);
    Q_INVOKABLE void refreshWindows();
    Q_INVOKABLE void setMinimizeGeometry(QObject* anchor, const QString& address, int x, int y, int width, int height);
    Q_INVOKABLE void clearMinimizeGeometry(QObject* anchor, const QString& address);

signals:
    void activeWindowChanged();
    void lastActiveWindowChanged();
    void windowListChanged();
    void pendingFocusAddressChanged();
    void highlightedAddressChanged();

private:
    bool isWindowOnWorkspaceMap(const QVariantMap& win, const QVariant& wsTarget, bool includeAll) const;
    static int workspaceId(const QVariantMap& win);
    static bool isNumeric(const QVariant& value);
    static QStringList namesList(const QVariant& names);
    static QStringList windowNames(const QVariantMap& window);
    static QString normaliseAppName(QString name);
    static bool isGameClass(const QString& name);
    static bool containsAtBoundary(const QString& haystack, const QString& needle);

    std::unique_ptr<WindowsBackend> m_backend;
    WorkspacesPort* m_workspaces = nullptr;
    MonitorsPort* m_monitors = nullptr;
};

} // namespace caelestia::port
