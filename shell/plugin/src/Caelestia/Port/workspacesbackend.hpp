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

    virtual QVariantList workspaces() const = 0;
    virtual int activeId() const = 0;
    virtual QVariantMap activeByOutput() const = 0;
    virtual double swipeOffset() const = 0;
    virtual QVariantMap swipeOffsetByOutput() const = 0;
    virtual bool showingDesktop() const = 0;
    virtual QString currentActivity() const = 0;
    virtual uint rows() const = 0;
    virtual int indexForId(const QString& id) const = 0;
    virtual QString uuidForIndex(int index) const = 0;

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

    QVariantList workspaces() const override;
    int activeId() const override;
    QVariantMap activeByOutput() const override;
    double swipeOffset() const override;
    QVariantMap swipeOffsetByOutput() const override;
    bool showingDesktop() const override;
    QString currentActivity() const override;
    uint rows() const override;
    int indexForId(const QString& id) const override;
    QString uuidForIndex(int index) const override;

    void switchTo(const QString& id, const QString& output) override;
    void createWorkspace(const QString& name) override;
    void removeWorkspace(const QString& id) override;
    void setDesktop(int desktopId) override;
    void nextDesktop() override;
    void previousDesktop() override;
    void setShowingDesktop(bool showing) override;

private:
    caelestia::services::KWinWorkspaceState* state() const;
    void attach();

    bool m_attached = false;
};

/// Test adapter: an in-memory workspace model with the same contract.
class FakeWorkspacesBackend final : public WorkspacesBackend {
public:
    QVariantList workspacesList = {
        QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-1") }, { QStringLiteral("name"), QStringLiteral("1") },
            { QStringLiteral("index"), 1 }, { QStringLiteral("active"), true } },
    };
    int activeIdValue = 1;
    QVariantMap activeByOutputMap;
    double swipeOffsetValue = 0.0;
    QVariantMap swipeOffsetByOutputMap;
    bool showingDesktopValue = false;
    QString currentActivityValue;
    uint rowsValue = 1;
    QString lastSwitchId;
    QString lastSwitchOutput;

    QVariantList workspaces() const override { return workspacesList; }

    int activeId() const override { return activeIdValue; }

    QVariantMap activeByOutput() const override { return activeByOutputMap; }

    double swipeOffset() const override { return swipeOffsetValue; }

    QVariantMap swipeOffsetByOutput() const override { return swipeOffsetByOutputMap; }

    bool showingDesktop() const override { return showingDesktopValue; }

    QString currentActivity() const override { return currentActivityValue; }

    uint rows() const override { return rowsValue; }

    int indexForId(const QString& id) const override;
    QString uuidForIndex(int index) const override;

    void switchTo(const QString& id, const QString& output) override;
    void createWorkspace(const QString& name) override;
    void removeWorkspace(const QString& id) override;
    void setDesktop(int desktopId) override;
    void nextDesktop() override;
    void previousDesktop() override;
    void setShowingDesktop(bool showing) override;

private:
    int resolve(const QString& id) const;
    void setActiveIndex(int index, const QString& output);
};

} // namespace caelestia::port
