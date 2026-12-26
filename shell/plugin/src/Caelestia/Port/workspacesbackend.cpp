#include "workspacesbackend.hpp"

#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QTimer>
#include <algorithm>

#include "kwinworkspacestate.hpp"

namespace caelestia::port {

KwinWorkspacesBackend::KwinWorkspacesBackend(QObject* parent)
    : WorkspacesBackend(parent) {
    QTimer::singleShot(0, this, &KwinWorkspacesBackend::attach);
}

caelestia::services::KWinWorkspaceState* KwinWorkspacesBackend::state() {
    auto* state = caelestia::services::KWinWorkspaceState::instance();
    if (!state)
        state = new caelestia::services::KWinWorkspaceState;
    if (!m_attached)
        attach();
    return state;
}

void KwinWorkspacesBackend::attach() {
    auto* state = caelestia::services::KWinWorkspaceState::instance();
    if (m_attached || !state)
        return;
    m_attached = true;
    for (const auto signal : { &caelestia::services::KWinWorkspaceState::activeIdChanged,
             &caelestia::services::KWinWorkspaceState::activeByOutputChanged,
             &caelestia::services::KWinWorkspaceState::workspacesChanged,
             &caelestia::services::KWinWorkspaceState::swipeOffsetChanged,
             &caelestia::services::KWinWorkspaceState::swipeOffsetByOutputChanged,
             &caelestia::services::KWinWorkspaceState::showingDesktopChanged }) {
        connect(state, signal, this, [this]() {
            notifyChanged();
        });
    }
}

QVariantList KwinWorkspacesBackend::workspaces() {
    const auto* s = state();
    return s ? s->workspaces() : QVariantList{};
}

int KwinWorkspacesBackend::activeId() {
    const auto* s = state();
    return s ? s->activeId() : 0;
}

QVariantMap KwinWorkspacesBackend::activeByOutput() {
    const auto* s = state();
    return s ? s->activeByOutput() : QVariantMap{};
}

double KwinWorkspacesBackend::swipeOffset() {
    const auto* s = state();
    return s ? s->swipeOffset() : 0.0;
}

QVariantMap KwinWorkspacesBackend::swipeOffsetByOutput() {
    const auto* s = state();
    return s ? s->swipeOffsetByOutput() : QVariantMap{};
}

bool KwinWorkspacesBackend::showingDesktop() {
    const auto* s = state();
    return s ? s->showingDesktop() : false;
}

int KwinWorkspacesBackend::indexForId(const QString& id) {
    const auto* s = state();
    return s ? s->indexForId(id) : -1;
}

QString KwinWorkspacesBackend::uuidForIndex(int index) {
    const auto* s = state();
    return s ? s->uuidForIndex(index) : QString();
}

QString KwinWorkspacesBackend::trackerStatus() {
    return m_trackerStatus;
}

QString KwinWorkspacesBackend::trackerDetail() {
    return m_trackerDetail;
}

bool KwinWorkspacesBackend::trackerIntrospected() const {
    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return false;
    const QDBusMessage probe =
        QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Caelestia/Workspaces"),
            QStringLiteral("org.freedesktop.DBus.Introspectable"), QStringLiteral("Introspect"));
    const QDBusMessage reply = bus.call(probe, QDBus::Block, 1000);
    return reply.type() == QDBusMessage::ReplyMessage &&
           reply.arguments().value(0).toString().contains(QStringLiteral("SetDesktop"));
}

void KwinWorkspacesBackend::setTracker(const QString& status, const QString& detail) {
    if (m_trackerStatus == status && m_trackerDetail == detail)
        return;
    m_trackerStatus = status;
    m_trackerDetail = detail;
    notifyTrackerChanged();
}

void KwinWorkspacesBackend::refreshTracker() {
    auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    if (!config->group(QStringLiteral("Plugins")).readEntry(QStringLiteral("kwin_workspace_trackerEnabled"), false)) {
        setTracker(QStringLiteral("ok"), QString());
        return;
    }

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        setTracker(QStringLiteral("unknown"), QString());
        return;
    }

    if (trackerIntrospected()) {
        setTracker(QStringLiteral("ok"), QString());
        return;
    }

    QDBusMessage load = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"),
        QStringLiteral("org.kde.kwin.Effects"), QStringLiteral("loadEffect"));
    load << QStringLiteral("kwin_workspace_tracker");
    bus.call(load, QDBus::Block, 1000);

    if (trackerIntrospected()) {
        setTracker(QStringLiteral("ok"), QString());
        return;
    }

    setTracker(QStringLiteral("missing"), QStringLiteral("not registered by KWin"));
}

void KwinWorkspacesBackend::switchTo(const QString& id, const QString& output) {
    if (auto* s = state())
        s->switchTo(id, output);
}

void KwinWorkspacesBackend::createWorkspace(const QString& name) {
    if (auto* s = state())
        s->createWorkspace(name);
}

void KwinWorkspacesBackend::removeWorkspace(const QString& id) {
    if (auto* s = state())
        s->removeWorkspace(id);
}

void KwinWorkspacesBackend::setDesktop(int desktopId) {
    if (auto* s = state())
        s->setDesktop(desktopId);
}

void KwinWorkspacesBackend::nextDesktop() {
    if (auto* s = state())
        s->nextDesktop();
}

void KwinWorkspacesBackend::previousDesktop() {
    if (auto* s = state())
        s->previousDesktop();
}

void KwinWorkspacesBackend::setShowingDesktop(bool showing) {
    if (auto* s = state())
        s->setShowingDesktop(showing);
}

} // namespace caelestia::port
