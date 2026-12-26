#include "workspacesbackend.hpp"

#include <QTimer>
#include <algorithm>

#include "kwinworkspacestate.hpp"

namespace caelestia::port {

KwinWorkspacesBackend::KwinWorkspacesBackend(QObject* parent)
    : WorkspacesBackend(parent) {
    QTimer::singleShot(0, this, &KwinWorkspacesBackend::attach);
}

caelestia::services::KWinWorkspaceState* KwinWorkspacesBackend::state() const {
    auto* state = caelestia::services::KWinWorkspaceState::instance();
    if (state && !m_attached)
        const_cast<KwinWorkspacesBackend*>(this)->attach();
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
             &caelestia::services::KWinWorkspaceState::showingDesktopChanged,
             &caelestia::services::KWinWorkspaceState::currentActivityChanged,
             &caelestia::services::KWinWorkspaceState::rowsChanged }) {
        connect(state, signal, this, [this]() {
            notifyChanged();
        });
    }
}

QVariantList KwinWorkspacesBackend::workspaces() const {
    const auto* s = state();
    return s ? s->workspaces() : QVariantList{};
}

int KwinWorkspacesBackend::activeId() const {
    const auto* s = state();
    return s ? s->activeId() : 0;
}

QVariantMap KwinWorkspacesBackend::activeByOutput() const {
    const auto* s = state();
    return s ? s->activeByOutput() : QVariantMap{};
}

double KwinWorkspacesBackend::swipeOffset() const {
    const auto* s = state();
    return s ? s->swipeOffset() : 0.0;
}

QVariantMap KwinWorkspacesBackend::swipeOffsetByOutput() const {
    const auto* s = state();
    return s ? s->swipeOffsetByOutput() : QVariantMap{};
}

bool KwinWorkspacesBackend::showingDesktop() const {
    const auto* s = state();
    return s ? s->showingDesktop() : false;
}

QString KwinWorkspacesBackend::currentActivity() const {
    const auto* s = state();
    return s ? s->currentActivity() : QString();
}

uint KwinWorkspacesBackend::rows() const {
    const auto* s = state();
    return s ? s->rows() : 1;
}

int KwinWorkspacesBackend::indexForId(const QString& id) const {
    const auto* s = state();
    return s ? s->indexForId(id) : -1;
}

QString KwinWorkspacesBackend::uuidForIndex(int index) const {
    const auto* s = state();
    return s ? s->uuidForIndex(index) : QString();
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

int FakeWorkspacesBackend::indexForId(const QString& id) const {
    for (int i = 0; i < workspacesList.size(); ++i) {
        if (workspacesList.at(i).toMap().value(QStringLiteral("id")).toString() == id)
            return i + 1;
    }
    return -1;
}

QString FakeWorkspacesBackend::uuidForIndex(int index) const {
    if (index < 1 || index > workspacesList.size())
        return {};
    return workspacesList.at(index - 1).toMap().value(QStringLiteral("id")).toString();
}

int FakeWorkspacesBackend::resolve(const QString& id) const {
    bool ok = false;
    const int numeric = id.toInt(&ok);
    if (ok && numeric > 0 && numeric <= workspacesList.size())
        return numeric;
    for (int i = 0; i < workspacesList.size(); ++i) {
        const QVariantMap ws = workspacesList.at(i).toMap();
        if (ws.value(QStringLiteral("id")).toString() == id || ws.value(QStringLiteral("name")).toString() == id)
            return i + 1;
    }
    return -1;
}

void FakeWorkspacesBackend::setActiveIndex(int index, const QString& output) {
    if (index < 1 || index > workspacesList.size())
        return;
    activeIdValue = index;
    for (int i = 0; i < workspacesList.size(); ++i) {
        QVariantMap ws = workspacesList.at(i).toMap();
        ws.insert(QStringLiteral("active"), i + 1 == index);
        workspacesList[i] = ws;
    }
    if (!output.isEmpty())
        activeByOutputMap.insert(output, index);
    notifyChanged();
}

void FakeWorkspacesBackend::switchTo(const QString& id, const QString& output) {
    lastSwitchId = id;
    lastSwitchOutput = output;
    const int index = resolve(id);
    if (index > 0)
        setActiveIndex(index, output);
}

void FakeWorkspacesBackend::createWorkspace(const QString& name) {
    const int index = workspacesList.size() + 1;
    const QString id = QStringLiteral("ws-%1").arg(index);
    workspacesList.append(QVariantMap{ { QStringLiteral("id"), id },
        { QStringLiteral("name"), name.isEmpty() ? QString::number(index) : name }, { QStringLiteral("index"), index },
        { QStringLiteral("active"), false } });
    notifyChanged();
}

void FakeWorkspacesBackend::removeWorkspace(const QString& id) {
    const int index = resolve(id);
    if (index <= 0)
        return;
    workspacesList.removeAt(index - 1);
    for (int i = 0; i < workspacesList.size(); ++i) {
        QVariantMap ws = workspacesList.at(i).toMap();
        ws.insert(QStringLiteral("index"), i + 1);
        workspacesList[i] = ws;
    }
    activeIdValue = std::min(activeIdValue, static_cast<int>(workspacesList.size()));
    if (activeIdValue < 1 && !workspacesList.isEmpty())
        activeIdValue = 1;
    notifyChanged();
}

void FakeWorkspacesBackend::setDesktop(int desktopId) {
    switchTo(QString::number(desktopId), QString());
}

void FakeWorkspacesBackend::nextDesktop() {
    if (workspacesList.isEmpty())
        return;
    const int next = activeIdValue >= workspacesList.size() ? 1 : activeIdValue + 1;
    setActiveIndex(next, QString());
}

void FakeWorkspacesBackend::previousDesktop() {
    if (workspacesList.isEmpty())
        return;
    const int previous = activeIdValue <= 1 ? workspacesList.size() : activeIdValue - 1;
    setActiveIndex(previous, QString());
}

void FakeWorkspacesBackend::setShowingDesktop(bool showing) {
    showingDesktopValue = showing;
    notifyChanged();
}

} // namespace caelestia::port
