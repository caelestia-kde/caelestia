#include "desktopsettingsport.hpp"

namespace caelestia::port {

DesktopSettingsPort::DesktopSettingsPort(std::unique_ptr<DesktopSettingsBackend> backend, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(backend)) {}

DesktopSettingsPort::~DesktopSettingsPort() = default;

QString DesktopSettingsPort::lockScreenDisplay() const {
    return m_backend->lockScreenDisplay();
}

QString DesktopSettingsPort::lockScreenWallpaper() const {
    return m_backend->lockScreenWallpaper();
}

QString DesktopSettingsPort::webSearchProvider() const {
    return m_backend->webSearchProvider();
}

bool DesktopSettingsPort::setLockScreenDisplay(const QString& value) {
    const bool ok = m_backend->setLockScreenDisplay(value);
    if (ok)
        Q_EMIT lockScreenDisplayChanged();
    return ok;
}

bool DesktopSettingsPort::setLockScreenWallpaper(const QString& path) {
    const bool ok = m_backend->setLockScreenWallpaper(path);
    if (ok)
        Q_EMIT lockScreenWallpaperChanged();
    return ok;
}

bool DesktopSettingsPort::setFaceAuthEnabled(bool enabled) {
    return m_backend->setFaceAuthEnabled(enabled);
}

bool DesktopSettingsPort::setWebSearchProvider(const QString& id) {
    const bool ok = m_backend->setWebSearchProvider(id);
    if (ok)
        Q_EMIT webSearchProviderChanged();
    return ok;
}

bool DesktopSettingsPort::setPlasmaWallpaper(const QString& imagePath) {
    return m_backend->setPlasmaWallpaper(imagePath);
}

bool DesktopSettingsPort::setPlasmaWallpaperPlugin(const QString& pluginId) {
    return m_backend->setPlasmaWallpaperPlugin(pluginId);
}

} // namespace caelestia::port
