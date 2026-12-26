#include "monitorsport.hpp"

#include "workspacesport.hpp"

namespace caelestia::port {

MonitorsPort::MonitorsPort(std::unique_ptr<MonitorsBackend> backend, WorkspacesPort* workspaces, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(backend))
    , m_workspaces(workspaces) {
    connect(m_backend.get(), &MonitorsBackend::monitorsChanged, this, [this]() {
        Q_EMIT listChanged();
        Q_EMIT focusedChanged();
    });
    connect(m_backend.get(), &MonitorsBackend::activeOutputNameChanged, this, [this]() {
        Q_EMIT activeOutputNameChanged();
        Q_EMIT listChanged();
        Q_EMIT focusedChanged();
    });
    connect(m_backend.get(), &MonitorsBackend::fullscreenOutputsChanged, this, &MonitorsPort::fullscreenOutputsChanged);

    if (m_workspaces) {
        connect(m_workspaces, &WorkspacesPort::activeIdChanged, this, [this]() {
            Q_EMIT listChanged();
            Q_EMIT focusedChanged();
        });
        connect(m_workspaces, &WorkspacesPort::activeByOutputChanged, this, [this]() {
            Q_EMIT listChanged();
            Q_EMIT focusedChanged();
        });
        connect(m_workspaces, &WorkspacesPort::listChanged, this, [this]() {
            Q_EMIT listChanged();
            Q_EMIT focusedChanged();
        });
    }
}

MonitorsPort::~MonitorsPort() = default;

QVariantList MonitorsPort::list() const {
    QVariantList out = m_backend->monitors();
    if (m_workspaces) {
        const QVariantList workspaces = m_workspaces->list();
        for (QVariant& value : out) {
            QVariantMap monitor = value.toMap();
            const int wsId = m_workspaces->activeWorkspaceFor(monitor.value(QStringLiteral("name")).toString());
            if (wsId >= 1 && wsId <= workspaces.size())
                monitor.insert(QStringLiteral("activeWorkspace"), workspaces.at(wsId - 1));
            value = monitor;
        }
    }
    return out;
}

int MonitorsPort::count() const {
    return m_backend->monitors().size();
}

QVariantMap MonitorsPort::focused() const {
    const QString target = m_backend->focusedOutputName();
    if (target.isEmpty())
        return {};
    const QVariantList monitors = list();
    for (const QVariant& value : monitors) {
        const QVariantMap monitor = value.toMap();
        if (monitor.value(QStringLiteral("name")).toString() == target)
            return monitor;
    }
    return {};
}

QString MonitorsPort::focusedName() const {
    return focused().value(QStringLiteral("name")).toString();
}

QString MonitorsPort::activeOutputName() const {
    return m_backend->activeOutputName();
}

void MonitorsPort::setActiveOutputName(const QString& outputName) {
    m_backend->setActiveOutputName(outputName);
}

QStringList MonitorsPort::fullscreenOutputs() const {
    return m_backend->fullscreenOutputs();
}

QVariantMap MonitorsPort::forScreen(const QString& screenName) const {
    if (screenName.isEmpty())
        return {};
    const QVariantList monitors = list();
    for (const QVariant& value : monitors) {
        const QVariantMap monitor = value.toMap();
        if (monitor.value(QStringLiteral("name")).toString() == screenName)
            return monitor;
    }
    return {};
}

bool MonitorsPort::hasScreen(const QString& screenName) const {
    return !forScreen(screenName).isEmpty();
}

QString MonitorsPort::cursorOutputName() const {
    return m_backend->cursorOutputName();
}

QString MonitorsPort::focusedOutputName() const {
    return m_backend->focusedOutputName();
}

bool MonitorsPort::hasFullscreen() const {
    return !m_backend->fullscreenOutputs().isEmpty();
}

bool MonitorsPort::hasFullscreenOn(const QString& screenName) const {
    if (screenName.isEmpty())
        return hasFullscreen();
    return m_backend->fullscreenOutputs().contains(screenName);
}

} // namespace caelestia::port
