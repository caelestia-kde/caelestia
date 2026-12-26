#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <QVariantMap>
#include <memory>

#include "effectsbackend.hpp"
#include "monitorsport.hpp"
#include "windowsport.hpp"
#include "workspacesport.hpp"

namespace caelestia::port {

/// The shell's desktop port. QML asks this module for named effects and never
/// names a compositor, a config file or an IPC tool.
class DesktopPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap effects READ effects NOTIFY effectsChanged)
    Q_PROPERTY(WorkspacesPort* workspaces READ workspaces CONSTANT)
    Q_PROPERTY(MonitorsPort* monitors READ monitors CONSTANT)
    Q_PROPERTY(WindowsPort* windows READ windows CONSTANT)
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit DesktopPort(QObject* parent = nullptr);
    DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend, QString stateDir, QObject* parent = nullptr);
    DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend, std::unique_ptr<WorkspacesBackend> workspacesBackend,
        QString stateDir, QObject* parent = nullptr);
    DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend, std::unique_ptr<WorkspacesBackend> workspacesBackend,
        std::unique_ptr<MonitorsBackend> monitorsBackend, std::unique_ptr<WindowsBackend> windowsBackend,
        QString stateDir, QObject* parent = nullptr);
    ~DesktopPort() override;

    WorkspacesPort* workspaces() const { return m_workspaces; }

    MonitorsPort* monitors() const { return m_monitors; }

    WindowsPort* windows() const { return m_windows; }

    Q_INVOKABLE bool applyEffects(const QString& token, const QVariantMap& values);
    Q_INVOKABLE bool restoreEffects(const QString& token);
    Q_INVOKABLE bool hasEffectsSnapshot(const QString& token) const;
    Q_INVOKABLE QVariantMap effects() const;

signals:
    void effectsChanged();

private:
    [[nodiscard]] QString snapshotPath(const QString& token) const;

    std::unique_ptr<EffectsBackend> m_backend;
    QString m_stateDir;
    WorkspacesPort* m_workspaces = nullptr;
    MonitorsPort* m_monitors = nullptr;
    WindowsPort* m_windows = nullptr;
};

} // namespace caelestia::port
