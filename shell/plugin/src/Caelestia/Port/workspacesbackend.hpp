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

    virtual void switchTo(const QString& id, const QString& output) = 0;
    virtual void createWorkspace(const QString& name) = 0;
    virtual void removeWorkspace(const QString& id) = 0;
    virtual void setDesktop(int desktopId) = 0;
    virtual void nextDesktop() = 0;
    virtual void previousDesktop() = 0;
    virtual void setShowingDesktop(bool showing) = 0;

signals:
    void changed();

protected:
    void notifyChanged() { Q_EMIT changed(); }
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

    bool m_attached = false;
};

} // namespace caelestia::port
