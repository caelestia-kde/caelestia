#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <QVariantMap>
#include <memory>

#include "effectsbackend.hpp"

namespace caelestia::port {

/// The shell's desktop port. QML asks this module for named effects and never
/// names a compositor, a config file or an IPC tool.
class DesktopPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap effects READ effects NOTIFY effectsChanged)
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit DesktopPort(QObject* parent = nullptr);
    DesktopPort(std::unique_ptr<EffectsBackend> backend, QString stateDir, QObject* parent = nullptr);
    ~DesktopPort() override;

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
};

} // namespace caelestia::port
