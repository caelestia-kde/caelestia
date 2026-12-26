#include "workspacesport.hpp"

namespace caelestia::port {

WorkspacesPort::WorkspacesPort(std::unique_ptr<WorkspacesBackend> backend, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(backend)) {
    connect(m_backend.get(), &WorkspacesBackend::changed, this, [this]() {
        Q_EMIT listChanged();
        Q_EMIT activeIdChanged();
        Q_EMIT activeByOutputChanged();
        Q_EMIT swipeOffsetChanged();
        Q_EMIT swipeOffsetByOutputChanged();
        Q_EMIT showingDesktopChanged();
    });
    connect(m_backend.get(), &WorkspacesBackend::trackerChanged, this, &WorkspacesPort::trackerChanged);
}

WorkspacesPort::~WorkspacesPort() = default;

QVariantList WorkspacesPort::list() const {
    return m_backend->workspaces();
}

int WorkspacesPort::activeId() const {
    return m_backend->activeId();
}

QVariantMap WorkspacesPort::activeByOutput() const {
    return m_backend->activeByOutput();
}

double WorkspacesPort::swipeOffset() const {
    return m_backend->swipeOffset();
}

QVariantMap WorkspacesPort::swipeOffsetByOutput() const {
    return m_backend->swipeOffsetByOutput();
}

bool WorkspacesPort::showingDesktop() const {
    return m_backend->showingDesktop();
}

QString WorkspacesPort::trackerStatus() const {
    return m_backend->trackerStatus();
}

QString WorkspacesPort::trackerDetail() const {
    return m_backend->trackerDetail();
}

int WorkspacesPort::indexForId(const QString& id) const {
    return m_backend->indexForId(id);
}

QString WorkspacesPort::uuidForIndex(int index) const {
    return m_backend->uuidForIndex(index);
}

int WorkspacesPort::activeWorkspaceFor(const QString& screenName) const {
    const int perOutput = screenName.isEmpty() ? 0 : activeByOutput().value(screenName).toInt();
    if (perOutput > 0)
        return perOutput;
    const int active = activeId();
    return active > 0 ? active : 1;
}

QString WorkspacesPort::activeWorkspaceUuidFor(const QString& screenName) const {
    const int wsId = activeWorkspaceFor(screenName);
    const QVariantList workspaces = list();
    if (wsId < 1 || wsId > workspaces.size())
        return {};
    return workspaces.at(wsId - 1).toMap().value(QStringLiteral("id")).toString();
}

bool WorkspacesPort::workspaceOnOtherScreen(int wsId, const QString& screenName) const {
    if (screenName.isEmpty() || wsId <= 0)
        return false;
    const QVariantMap byOutput = activeByOutput();
    for (auto it = byOutput.cbegin(); it != byOutput.cend(); ++it) {
        if (it.key() != screenName && it.value().toInt() == wsId)
            return true;
    }
    return false;
}

void WorkspacesPort::switchTo(const QString& id, const QString& output) {
    m_backend->switchTo(id, output);
}

void WorkspacesPort::createWorkspace(const QString& name) {
    m_backend->createWorkspace(name);
}

void WorkspacesPort::removeWorkspace(const QString& id) {
    m_backend->removeWorkspace(id);
}

void WorkspacesPort::setDesktop(int desktopId) {
    m_backend->setDesktop(desktopId);
}

void WorkspacesPort::nextDesktop() {
    m_backend->nextDesktop();
}

void WorkspacesPort::previousDesktop() {
    m_backend->previousDesktop();
}

void WorkspacesPort::setShowingDesktop(bool showing) {
    m_backend->setShowingDesktop(showing);
}

void WorkspacesPort::refreshTracker() {
    m_backend->refreshTracker();
}

} // namespace caelestia::port
