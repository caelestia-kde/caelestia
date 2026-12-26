#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

namespace caelestia::services {

class KWinWorkspaceState;

}

namespace caelestia::port {

/// The desktop-facing half of the workspaces noun. QML policy and bindings
/// stay in WorkspacesPort; an adapter owns the compositor's workspace state.
class WorkspacesBackend : public QObject {
    Q_OBJECT

public:
    explicit WorkspacesBackend(QObject* parent = nullptr)
        : QObject(parent) {}

    ~WorkspacesBackend() override = default;

    virtual QVariantList workspaces() = 0;
    virtual int activeId() = 0;
    virtual QVariantMap activeByOutput() = 0;
    virtual double swipeOffset() = 0;
    virtual QVariantMap swipeOffsetByOutput() = 0;
    virtual bool showingDesktop() = 0;
    virtual int indexForId(const QString& id) = 0;
    virtual QString uuidForIndex(int index) = 0;
    virtual QString trackerStatus() = 0;
    virtual QString trackerDetail() = 0;
    virtual void refreshTracker() = 0;

    virtual void switchTo(const QString& id, const QString& output) = 0;
    virtual void createWorkspace(const QString& name) = 0;
    virtual void removeWorkspace(const QString& id) = 0;
    virtual void setDesktop(int desktopId) = 0;
    virtual void nextDesktop() = 0;
    virtual void previousDesktop() = 0;
    virtual void setShowingDesktop(bool showing) = 0;

signals:
    void changed();
    void trackerChanged();

protected:
    void notifyChanged() { Q_EMIT changed(); }

    void notifyTrackerChanged() { Q_EMIT trackerChanged(); }
};

/// The KDE adapter, wrapping KWinWorkspaceState.
class KwinWorkspacesBackend final : public WorkspacesBackend {
public:
    explicit KwinWorkspacesBackend(QObject* parent = nullptr);

    QVariantList workspaces() override;
    int activeId() override;
    QVariantMap activeByOutput() override;
    double swipeOffset() override;
    QVariantMap swipeOffsetByOutput() override;
    bool showingDesktop() override;
    int indexForId(const QString& id) override;
    QString uuidForIndex(int index) override;
    QString trackerStatus() override;
    QString trackerDetail() override;
    void refreshTracker() override;

    void switchTo(const QString& id, const QString& output) override;
    void createWorkspace(const QString& name) override;
    void removeWorkspace(const QString& id) override;
    void setDesktop(int desktopId) override;
    void nextDesktop() override;
    void previousDesktop() override;
    void setShowingDesktop(bool showing) override;

private:
    caelestia::services::KWinWorkspaceState* state();
    void attach();
    void probeTracker(bool tryLoad);
    void loadTrackerEffect();
    void setTracker(const QString& status, const QString& detail);

    bool m_attached = false;
    bool m_trackerRefreshing = false;
    QString m_trackerStatus = QStringLiteral("unknown");
    QString m_trackerDetail;
};

} // namespace caelestia::port
