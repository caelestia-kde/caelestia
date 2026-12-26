#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <memory>

#include "monitorsbackend.hpp"

namespace caelestia::port {

class WorkspacesPort;

/// The shell's monitors noun. QML asks this object for output metadata and
/// fullscreen state without touching screens or compositor singleton calls.
class MonitorsPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList list READ list NOTIFY listChanged)
    Q_PROPERTY(int count READ count NOTIFY listChanged)
    Q_PROPERTY(QVariantMap focused READ focused NOTIFY focusedChanged)
    Q_PROPERTY(QString focusedName READ focusedName NOTIFY focusedChanged)
    Q_PROPERTY(QString activeOutputName READ activeOutputName WRITE setActiveOutputName NOTIFY activeOutputNameChanged)
    Q_PROPERTY(QStringList fullscreenOutputs READ fullscreenOutputs NOTIFY fullscreenOutputsChanged)
    QML_ANONYMOUS

public:
    explicit MonitorsPort(
        std::unique_ptr<MonitorsBackend> backend, WorkspacesPort* workspaces, QObject* parent = nullptr);
    ~MonitorsPort() override;

    QVariantList list() const;
    int count() const;
    QVariantMap focused() const;
    QString focusedName() const;
    QString activeOutputName() const;
    Q_INVOKABLE void setActiveOutputName(const QString& outputName);
    QStringList fullscreenOutputs() const;

    Q_INVOKABLE QVariantMap forScreen(const QString& screenName) const;
    Q_INVOKABLE bool hasScreen(const QString& screenName) const;
    Q_INVOKABLE QString cursorOutputName() const;
    Q_INVOKABLE QString focusedOutputName() const;
    Q_INVOKABLE bool hasFullscreen() const;
    Q_INVOKABLE bool hasFullscreenOn(const QString& screenName) const;

signals:
    void listChanged();
    void focusedChanged();
    void activeOutputNameChanged();
    void fullscreenOutputsChanged();

private:
    std::unique_ptr<MonitorsBackend> m_backend;
    WorkspacesPort* m_workspaces = nullptr;
};

} // namespace caelestia::port
