#pragma once

#include <QObject>
#include <QString>

namespace caelestia::port {

/// The desktop-settings half of the desktop port. QML reads and writes the
/// lock screen, Plasma wallpaper bridge and KIO web shortcut choices through
/// this interface instead of shelling out to config tools.
class DesktopSettingsBackend : public QObject {
    Q_OBJECT

public:
    explicit DesktopSettingsBackend(QObject* parent = nullptr)
        : QObject(parent) {}

    ~DesktopSettingsBackend() override = default;

    virtual QString lockScreenDisplay() const = 0;
    virtual bool setLockScreenDisplay(const QString& value) = 0;
    virtual QString lockScreenWallpaper() const = 0;
    virtual bool setLockScreenWallpaper(const QString& path) = 0;
    virtual bool setFaceAuthEnabled(bool enabled) = 0;
    virtual QString webSearchProvider() const = 0;
    virtual bool setWebSearchProvider(const QString& id) = 0;
    virtual bool setPlasmaWallpaper(const QString& imagePath) = 0;
    virtual bool setPlasmaWallpaperPlugin(const QString& pluginId) = 0;
};

/// The KDE adapter, backed by KConfig files, Plasma's scripting D-Bus
/// interface and KUriFilter's reconfigure signal.
class KwinDesktopSettingsBackend final : public DesktopSettingsBackend {
public:
    explicit KwinDesktopSettingsBackend(QObject* parent = nullptr);
    ~KwinDesktopSettingsBackend() override;

    QString lockScreenDisplay() const override;
    bool setLockScreenDisplay(const QString& value) override;
    QString lockScreenWallpaper() const override;
    bool setLockScreenWallpaper(const QString& path) override;
    bool setFaceAuthEnabled(bool enabled) override;
    QString webSearchProvider() const override;
    bool setWebSearchProvider(const QString& id) override;
    bool setPlasmaWallpaper(const QString& imagePath) override;
    bool setPlasmaWallpaperPlugin(const QString& pluginId) override;
};

} // namespace caelestia::port
