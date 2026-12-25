#include "effectsbackend.hpp"

#include <qdbusconnection.h>
#include <qdbusmessage.h>

#include <KConfig>
#include <KConfigGroup>
#include <KSharedConfig>

namespace caelestia::port {

namespace {

void syncConfig(const KSharedConfig::Ptr& config) {
#if KCONFIG_VERSION_MAJOR > 6 || (KCONFIG_VERSION_MAJOR == 6 && KCONFIG_VERSION_MINOR >= 33)
    config->syncNow();
#else
    config->sync();
#endif
}

} // namespace

bool KwinEffectsBackend::read(EffectsState& state) const {
    auto kwin = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    kwin->reparseConfiguration();
    state.blur = kwin->group(QStringLiteral("Plugins")).readEntry(QStringLiteral("blurEnabled"), true);

    auto kde = KSharedConfig::openConfig(QStringLiteral("kdeglobals"), KConfig::NoGlobals);
    kde->reparseConfiguration();
    state.animationFactor = kde->group(QStringLiteral("KDE")).readEntry(QStringLiteral("AnimationDurationFactor"), 1.0);
    return true;
}

bool KwinEffectsBackend::write(const EffectsState& state) {
    auto kwin = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    kwin->reparseConfiguration();
    KConfigGroup plugins = kwin->group(QStringLiteral("Plugins"));
    if (plugins.readEntry(QStringLiteral("blurEnabled"), !state.blur) != state.blur) {
        plugins.writeEntry(QStringLiteral("blurEnabled"), state.blur);
        syncConfig(kwin);
    }

    auto kde = KSharedConfig::openConfig(QStringLiteral("kdeglobals"), KConfig::NoGlobals);
    kde->reparseConfiguration();
    KConfigGroup general = kde->group(QStringLiteral("KDE"));
    const double factor = general.readEntry(QStringLiteral("AnimationDurationFactor"), 1.0);
    if (!qFuzzyCompare(factor, state.animationFactor)) {
        general.writeEntry(QStringLiteral("AnimationDurationFactor"), state.animationFactor);
        syncConfig(kde);
    }
    return true;
}

bool KwinEffectsBackend::reload() {
    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    bus.send(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")));
    return true;
}

} // namespace caelestia::port
