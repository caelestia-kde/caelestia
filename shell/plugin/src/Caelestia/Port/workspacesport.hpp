#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <memory>

#include "workspacesbackend.hpp"

namespace caelestia::port {

/// The shell's workspaces noun. QML asks this object for workspace state and
/// actions and never names a compositor.
class WorkspacesPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY listChanged)
    Q_PROPERTY(int activeId READ activeId NOTIFY activeIdChanged)
    Q_PROPERTY(QVariantMap activeByOutput READ activeByOutput NOTIFY activeByOutputChanged)
    Q_PROPERTY(double swipeOffset READ swipeOffset NOTIFY swipeOffsetChanged)
    Q_PROPERTY(QVariantMap swipeOffsetByOutput READ swipeOffsetByOutput NOTIFY swipeOffsetByOutputChanged)
    Q_PROPERTY(bool showingDesktop READ showingDesktop NOTIFY showingDesktopChanged)
    Q_PROPERTY(QString trackerStatus READ trackerStatus NOTIFY trackerChanged)
    Q_PROPERTY(QString trackerDetail READ trackerDetail NOTIFY trackerChanged)
    QML_ANONYMOUS

public:
    explicit WorkspacesPort(std::unique_ptr<WorkspacesBackend> backend, QObject* parent = nullptr);
    ~WorkspacesPort() override;

    QVariantList list() const;
    int activeId() const;
    QVariantMap activeByOutput() const;
    double swipeOffset() const;
    QVariantMap swipeOffsetByOutput() const;
    bool showingDesktop() const;
    QString trackerStatus() const;
    QString trackerDetail() const;

    Q_INVOKABLE int indexForId(const QString& id) const;
    Q_INVOKABLE QString uuidForIndex(int index) const;
    Q_INVOKABLE int activeWorkspaceFor(const QString& screenName) const;
    Q_INVOKABLE QString activeWorkspaceUuidFor(const QString& screenName) const;
    Q_INVOKABLE bool workspaceOnOtherScreen(int wsId, const QString& screenName) const;

    Q_INVOKABLE void switchTo(const QString& id, const QString& output = QString());
    Q_INVOKABLE void createWorkspace(const QString& name = QString());
    Q_INVOKABLE void removeWorkspace(const QString& id);
    Q_INVOKABLE void setDesktop(int desktopId);
    Q_INVOKABLE void nextDesktop();
    Q_INVOKABLE void previousDesktop();
    Q_INVOKABLE void setShowingDesktop(bool showing);
    Q_INVOKABLE void refreshTracker();

signals:
    void listChanged();
    void activeIdChanged();
    void activeByOutputChanged();
    void swipeOffsetChanged();
    void swipeOffsetByOutputChanged();
    void showingDesktopChanged();
    void trackerChanged();

private:
    std::unique_ptr<WorkspacesBackend> m_backend;
};

} // namespace caelestia::port
