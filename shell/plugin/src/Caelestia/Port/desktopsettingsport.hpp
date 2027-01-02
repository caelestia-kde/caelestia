#pragma once

#include <qqmlintegration.h>

#include <QObject>
#include <QString>
#include <memory>

#include "desktopsettingsbackend.hpp"

namespace caelestia::port {

/// The shell's desktop-settings noun. QML reads and writes KDE integration
/// settings through this object without naming config files or command tools.
class DesktopSettingsPort : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString lockScreenDisplay READ lockScreenDisplay NOTIFY lockScreenDisplayChanged)
    Q_PROPERTY(QString lockScreenWallpaper READ lockScreenWallpaper NOTIFY lockScreenWallpaperChanged)
    Q_PROPERTY(QString webSearchProvider READ webSearchProvider NOTIFY webSearchProviderChanged)
    QML_ANONYMOUS

public:
    explicit DesktopSettingsPort(std::unique_ptr<DesktopSettingsBackend> backend, QObject* parent = nullptr);
    ~DesktopSettingsPort() override;

    QString lockScreenDisplay() const;
    QString lockScreenWallpaper() const;
    QString webSearchProvider() const;

    Q_INVOKABLE bool setLockScreenDisplay(const QString& value);
    Q_INVOKABLE bool setLockScreenWallpaper(const QString& path);
    Q_INVOKABLE bool setFaceAuthEnabled(bool enabled);
    Q_INVOKABLE bool setWebSearchProvider(const QString& id);
    Q_INVOKABLE bool setPlasmaWallpaper(const QString& imagePath);
    Q_INVOKABLE bool setPlasmaWallpaperPlugin(const QString& pluginId);

signals:
    void lockScreenDisplayChanged();
    void lockScreenWallpaperChanged();
    void webSearchProviderChanged();

private:
    std::unique_ptr<DesktopSettingsBackend> m_backend;
};

} // namespace caelestia::port
