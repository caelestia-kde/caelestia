#include "desktopsettingsbackend.hpp"

#include <qdbusconnection.h>
#include <qdbusmessage.h>
#include <qjsonarray.h>
#include <qjsondocument.h>

#include <KConfig>
#include <KConfigGroup>
#include <KSharedConfig>

#include "kconfigsync.hpp"

namespace caelestia::port {

namespace {

KSharedConfig::Ptr openConfig(const QString& file) {
    const auto config = KSharedConfig::openConfig(file, KConfig::NoGlobals);
    config->reparseConfiguration();
    return config;
}

} // namespace

KwinDesktopSettingsBackend::KwinDesktopSettingsBackend(QObject* parent)
    : DesktopSettingsBackend(parent) {}

KwinDesktopSettingsBackend::~KwinDesktopSettingsBackend() = default;

QString KwinDesktopSettingsBackend::lockScreenDisplay() const {
    const auto config = openConfig(QStringLiteral("kscreenlockerrc"));
    return config->group(QStringLiteral("Greeter")).readEntry(QStringLiteral("LockScreenDisplay"), QString()).trimmed();
}

bool KwinDesktopSettingsBackend::setLockScreenDisplay(const QString& value) {
    const auto config = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    KConfigGroup greeter = config->group(QStringLiteral("Greeter"));
    greeter.writeEntry(QStringLiteral("LockScreenDisplay"), value, KConfigBase::Notify);
    return syncConfig(config);
}

QString KwinDesktopSettingsBackend::lockScreenWallpaper() const {
    const auto config = openConfig(QStringLiteral("kscreenlockerrc"));
    KConfigGroup greeter = config->group(QStringLiteral("Greeter"));
    KConfigGroup wallpaper(&greeter, QStringLiteral("Wallpaper"));
    KConfigGroup image(&wallpaper, QStringLiteral("org.kde.image"));
    const KConfigGroup general(&image, QStringLiteral("General"));
    QString path = general.readEntry(QStringLiteral("Image"), QString()).trimmed();
    if (path.startsWith(QStringLiteral("file://")))
        path = path.mid(7);
    return path;
}

bool KwinDesktopSettingsBackend::setLockScreenWallpaper(const QString& path) {
    const auto config = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    KConfigGroup greeter = config->group(QStringLiteral("Greeter"));
    KConfigGroup wallpaper(&greeter, QStringLiteral("Wallpaper"));
    KConfigGroup image(&wallpaper, QStringLiteral("org.kde.image"));
    KConfigGroup general(&image, QStringLiteral("General"));
    QString url = path;
    if (!path.isEmpty() && !path.startsWith(QStringLiteral("file://")))
        url = QStringLiteral("file://") + path;
    general.writeEntry(QStringLiteral("Image"), url, KConfigBase::Notify);
    return syncConfig(config);
}

bool KwinDesktopSettingsBackend::setFaceAuthEnabled(bool enabled) {
    const auto config = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    KConfigGroup authenticators = config->group(QStringLiteral("Authenticators"));
    authenticators.writeEntry(QStringLiteral("Face"), enabled, KConfigBase::Notify);
    return syncConfig(config);
}

QString KwinDesktopSettingsBackend::webSearchProvider() const {
    const auto config = openConfig(QStringLiteral("kuriikwsfilterrc"));
    return config->group(QStringLiteral("General"))
        .readEntry(QStringLiteral("DefaultWebShortcut"), QString())
        .trimmed();
}

bool KwinDesktopSettingsBackend::setWebSearchProvider(const QString& id) {
    const auto config = KSharedConfig::openConfig(QStringLiteral("kuriikwsfilterrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    KConfigGroup general = config->group(QStringLiteral("General"));
    general.writeEntry(QStringLiteral("DefaultWebShortcut"), id, KConfigBase::Notify);
    const bool synced = syncConfig(config);

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        const QDBusMessage message = QDBusMessage::createSignal(
            QStringLiteral("/"), QStringLiteral("org.kde.KUriFilterPlugin"), QStringLiteral("configure"));
        bus.send(message);
    }
    return synced;
}

bool KwinDesktopSettingsBackend::setPlasmaWallpaper(const QString& imagePath) {
    if (imagePath.isEmpty())
        return false;

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;

    QJsonArray array;
    array.append(imagePath);
    const QByteArray serialized = QJsonDocument(array).toJson(QJsonDocument::Compact);
    const QString quoted = QString::fromUtf8(serialized.mid(1, serialized.size() - 2));
    const QString script = QStringLiteral("var allDesktops = desktops();"
                                          "for (var i = 0; i < allDesktops.length; i++) {"
                                          "    var d = allDesktops[i];"
                                          "    d.currentConfigGroup = [\"Wallpaper\", \"org.kde.image\", \"General\"];"
                                          "    d.writeConfig(\"Image\", \"file://\" + %1);"
                                          "}")
                               .arg(quoted);

    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"),
        QStringLiteral("/PlasmaShell"), QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    message << script;
    return bus.send(message);
}

bool KwinDesktopSettingsBackend::setPlasmaWallpaperPlugin(const QString& pluginId) {
    if (pluginId.isEmpty())
        return false;

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;

    QJsonArray array;
    array.append(pluginId);
    const QByteArray serialized = QJsonDocument(array).toJson(QJsonDocument::Compact);
    const QString quoted = QString::fromUtf8(serialized.mid(1, serialized.size() - 2));
    const QString script = QStringLiteral("var allDesktops = desktops();"
                                          "for (var i = 0; i < allDesktops.length; i++) {"
                                          "    allDesktops[i].wallpaperPlugin = %1;"
                                          "}")
                               .arg(quoted);

    QDBusMessage message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"),
        QStringLiteral("/PlasmaShell"), QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    message << script;
    return bus.send(message);
}

} // namespace caelestia::port
