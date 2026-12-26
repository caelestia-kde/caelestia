#include "monitorsbackend.hpp"

#include <QGuiApplication>
#include <QScreen>

#include "kwinactivewindowbridge.hpp"

namespace caelestia::port {

KwinMonitorsBackend::KwinMonitorsBackend(QObject* parent)
    : MonitorsBackend(parent) {}

KwinMonitorsBackend::~KwinMonitorsBackend() = default;

caelestia::services::KWinActiveWindowBridge* KwinMonitorsBackend::bridge() {
    if (m_bridge)
        return m_bridge;

    m_bridge = caelestia::services::KWinActiveWindowBridge::instance();
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::activeOutputNameChanged, this, [this]() {
        refreshCursorOutputName();
        notifyActiveOutputNameChanged();
        notifyMonitorsChanged();
    });
    connect(m_bridge, &caelestia::services::KWinActiveWindowBridge::fullscreenOutputsChanged, this, [this]() {
        notifyFullscreenOutputsChanged();
    });

    if (qGuiApp) {
        connect(qGuiApp, &QGuiApplication::screenAdded, this, [this](QScreen* screen) {
            watchScreen(screen);
            refreshCursorOutputName();
            notifyMonitorsChanged();
        });
        connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen*) {
            refreshCursorOutputName();
            notifyMonitorsChanged();
        });
        connect(qGuiApp, &QGuiApplication::primaryScreenChanged, this, [this](QScreen*) {
            notifyMonitorsChanged();
        });
        for (QScreen* screen : QGuiApplication::screens())
            watchScreen(screen);
    }

    refreshCursorOutputName();
    return m_bridge;
}

void KwinMonitorsBackend::watchScreen(QScreen* screen) {
    if (!screen)
        return;
    connect(screen, &QScreen::geometryChanged, this, [this]() {
        notifyMonitorsChanged();
    });
    connect(screen, &QScreen::logicalDotsPerInchChanged, this, [this](qreal) {
        notifyMonitorsChanged();
    });
}

bool KwinMonitorsBackend::hasScreen(const QString& name) const {
    if (name.isEmpty() || !qGuiApp)
        return false;
    for (QScreen* screen : QGuiApplication::screens()) {
        if (screen->name() == name)
            return true;
    }
    return false;
}

void KwinMonitorsBackend::refreshCursorOutputName() {
    if (!m_bridge)
        return;
    const QString name = m_bridge->cursorOutputName();
    if (hasScreen(name))
        m_cursorOutputName = name;
    else if (!hasScreen(m_cursorOutputName))
        m_cursorOutputName.clear();
}

QString KwinMonitorsBackend::focusedOutputName() {
    const QString active = bridge()->activeOutputName();
    if (hasScreen(active))
        return active;
    if (hasScreen(m_cursorOutputName))
        return m_cursorOutputName;
    if (!qGuiApp)
        return {};
    if (QScreen* primary = QGuiApplication::primaryScreen())
        return primary->name();
    const auto screens = QGuiApplication::screens();
    return screens.isEmpty() ? QString() : screens.first()->name();
}

QVariantList KwinMonitorsBackend::monitors() {
    bridge();
    if (!qGuiApp)
        return {};
    const QString focused = focusedOutputName();
    QVariantList out;
    const auto screens = QGuiApplication::screens();
    for (int i = 0; i < screens.size(); ++i) {
        QScreen* screen = screens.at(i);
        const QRect geometry = screen->geometry();
        out.append(QVariantMap{ { QStringLiteral("id"), i }, { QStringLiteral("name"), screen->name() },
            { QStringLiteral("focused"), screen->name() == focused },
            { QStringLiteral("scale"), screen->devicePixelRatio() }, { QStringLiteral("x"), geometry.x() },
            { QStringLiteral("y"), geometry.y() }, { QStringLiteral("width"), geometry.width() },
            { QStringLiteral("height"), geometry.height() } });
    }
    return out;
}

QString KwinMonitorsBackend::activeOutputName() {
    return bridge()->activeOutputName();
}

void KwinMonitorsBackend::setActiveOutputName(const QString& outputName) {
    bridge()->setActiveOutputName(outputName);
}

QString KwinMonitorsBackend::cursorOutputName() {
    return bridge()->cursorOutputName();
}

QStringList KwinMonitorsBackend::fullscreenOutputs() {
    return bridge()->fullscreenOutputs();
}

} // namespace caelestia::port
