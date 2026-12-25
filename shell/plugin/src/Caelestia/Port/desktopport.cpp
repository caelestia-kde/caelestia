#include "desktopport.hpp"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>

namespace caelestia::port {

namespace {

QString defaultStateDir() {
    QString state = qEnvironmentVariable("XDG_STATE_HOME");
    if (state.isEmpty())
        state = QDir::homePath() + QStringLiteral("/.local/state");
    return state + QStringLiteral("/caelestia/effects");
}

} // namespace

DesktopPort::DesktopPort(QObject* parent)
    : DesktopPort(std::make_unique<KwinEffectsBackend>(), defaultStateDir(), parent) {}

DesktopPort::DesktopPort(std::unique_ptr<EffectsBackend> backend, QString stateDir, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(backend))
    , m_stateDir(std::move(stateDir)) {}

DesktopPort::~DesktopPort() = default;

bool DesktopPort::validToken(const QString& token) const {
    static const QRegularExpression pattern(QStringLiteral("^[A-Za-z0-9_-]+$"));
    return pattern.match(token).hasMatch();
}

QString DesktopPort::snapshotPath(const QString& token) const {
    return m_stateDir + QLatin1Char('/') + token + QStringLiteral(".json");
}

bool DesktopPort::saveSnapshot(const QString& path, const EffectsState& state) const {
    const QDir dir = QFileInfo(path).dir();
    if (!dir.exists() && !dir.mkpath(QStringLiteral(".")))
        return false;

    QJsonObject object;
    object.insert(QStringLiteral("blur"), state.blur);
    object.insert(QStringLiteral("animationFactor"), state.animationFactor);

    QSaveFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    const QByteArray payload = QJsonDocument(object).toJson(QJsonDocument::Compact);
    if (file.write(payload) != payload.size()) {
        file.cancelWriting();
        return false;
    }
    return file.commit();
}

bool DesktopPort::loadSnapshot(const QString& path, EffectsState& state) const {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return false;
    const QJsonObject object = document.object();
    if (!object.value(QStringLiteral("blur")).isBool() ||
        !object.value(QStringLiteral("animationFactor")).isDouble())
        return false;
    state.blur = object.value(QStringLiteral("blur")).toBool();
    state.animationFactor = object.value(QStringLiteral("animationFactor")).toDouble();
    return true;
}

bool DesktopPort::applyEffects(const QString& token, const QVariantMap& values) {
    if (!validToken(token) || values.isEmpty())
        return false;

    const bool touchesBlur = values.contains(QStringLiteral("blur"));
    const bool touchesAnimations = values.contains(QStringLiteral("animations"));
    if (!touchesBlur && !touchesAnimations)
        return false;

    EffectsState current;
    if (!m_backend->read(current))
        return false;

    EffectsState desired = current;
    if (touchesBlur)
        desired.blur = values.value(QStringLiteral("blur")).toBool();
    if (touchesAnimations)
        desired.animationFactor = values.value(QStringLiteral("animations")).toBool() ? 1.0 : 0.0;

    const QString path = snapshotPath(token);
    const bool created = !QFileInfo::exists(path);
    if (created && !saveSnapshot(path, current))
        return false;
    if (!m_backend->write(desired)) {
        if (created)
            QFile::remove(path);
        return false;
    }

    m_backend->reload();
    emit effectsChanged();
    return true;
}

bool DesktopPort::restoreEffects(const QString& token) {
    if (!validToken(token))
        return false;
    const QString path = snapshotPath(token);
    if (!QFileInfo::exists(path))
        return true;

    EffectsState snapshot;
    if (!loadSnapshot(path, snapshot))
        return false;
    if (!m_backend->write(snapshot))
        return false;

    QFile::remove(path);
    m_backend->reload();
    emit effectsChanged();
    return true;
}

bool DesktopPort::hasEffectsSnapshot(const QString& token) const {
    return validToken(token) && QFileInfo::exists(snapshotPath(token));
}

bool DesktopPort::reloadEffects() {
    const bool reloaded = m_backend->reload();
    emit effectsChanged();
    return reloaded;
}

QVariantMap DesktopPort::effects() {
    EffectsState state;
    if (!m_backend->read(state))
        return {};
    return {
        { QStringLiteral("blur"), state.blur },
        { QStringLiteral("animations"), state.animationFactor > 0.0 },
    };
}

} // namespace caelestia::port
