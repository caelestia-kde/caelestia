#include "kscreenosdbridge.hpp"

#include <qdbusconnection.h>
#include <qdbuserror.h>
#include <qdebug.h>
#include <qtimer.h>

namespace caelestia::services {

KscreenOsdAdaptor::KscreenOsdAdaptor(KscreenOsdBridge* parent)
    : QDBusAbstractAdaptor(parent)
    , m_bridge(parent) {}

void KscreenOsdAdaptor::showActionSelector() {
    emit m_bridge->actionSelectorRequested();
}

void KscreenOsdAdaptor::hideOsd() {
    emit m_bridge->hideRequested();
}

KscreenOsdBridge::KscreenOsdBridge(QObject* parent)
    : QObject(parent) {
    new KscreenOsdAdaptor(this);

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject(QStringLiteral("/org/kde/kscreen/osdService"), this))
        qWarning() << "Failed to register KScreen OSD bridge object:" << bus.lastError().message();

    m_serviceRegistered = bus.registerService(QStringLiteral("org.kde.kscreen.osdService"));
    if (!m_serviceRegistered) {
        qWarning() << "Could not acquire org.kde.kscreen.osdService; KScreen keeps handling its own display OSD";
        m_retryTimer = new QTimer(this);
        m_retryTimer->setInterval(2000);
        connect(m_retryTimer, &QTimer::timeout, this, &KscreenOsdBridge::claimService);
        m_retryTimer->start();
    }
}

void KscreenOsdBridge::claimService() {
    if (m_serviceRegistered)
        return;

    QDBusConnection bus = QDBusConnection::sessionBus();
    m_serviceRegistered = bus.registerService(QStringLiteral("org.kde.kscreen.osdService"));
    if (!m_serviceRegistered)
        return;

    if (m_retryTimer)
        m_retryTimer->stop();
    qDebug() << "Took over org.kde.kscreen.osdService from KScreen";
}

KscreenOsdBridge::~KscreenOsdBridge() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (m_serviceRegistered)
        bus.unregisterService(QStringLiteral("org.kde.kscreen.osdService"));
    bus.unregisterObject(QStringLiteral("/org/kde/kscreen/osdService"));
}

} // namespace caelestia::services
