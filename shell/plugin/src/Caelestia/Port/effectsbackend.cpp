#include "effectsbackend.hpp"

#include <KConfig>
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>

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

bool KwinEffectsBackend::read(EffectsState& state) {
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
    if (general.readEntry(QStringLiteral("AnimationDurationFactor"), state.animationFactor + 1.0) !=
        state.animationFactor) {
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

bool FakeEffectsBackend::read(EffectsState& out) {
    if (failRead)
        return false;
    out = state;
    return true;
}

bool FakeEffectsBackend::write(const EffectsState& next) {
    if (failWrite)
        return false;
    state = next;
    return true;
}

bool FakeEffectsBackend::reload() {
    ++reloads;
    return true;
}

} // namespace caelestia::port
