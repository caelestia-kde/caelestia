#include "desktopport.hpp"

#include <qdir.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qregularexpression.h>
#include <qsavefile.h>
#include <qstringlist.h>

namespace caelestia::port {

namespace {

QString defaultStateDir() {
    QString state = qEnvironmentVariable("XDG_STATE_HOME");
    if (state.isEmpty())
        state = QDir::homePath() + QStringLiteral("/.local/state");
    return state + QStringLiteral("/caelestia/effects");
}

QString defaultCacheDir() {
    QString cache = qEnvironmentVariable("XDG_CACHE_HOME");
    if (cache.isEmpty())
        cache = QDir::homePath() + QStringLiteral("/.cache");
    return cache + QStringLiteral("/caelestia");
}

bool isValidToken(const QString& token) {
    static const QRegularExpression s_pattern(QStringLiteral("^[A-Za-z0-9_-]+$"));
    return s_pattern.match(token).hasMatch();
}

bool saveSnapshot(const QString& path, const EffectsState& state) {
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

bool loadSnapshot(const QString& path, EffectsState& state) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return false;
    const QJsonObject object = document.object();
    if (!object.value(QStringLiteral("blur")).isBool() || !object.value(QStringLiteral("animationFactor")).isDouble())
        return false;
    state.blur = object.value(QStringLiteral("blur")).toBool();
    state.animationFactor = object.value(QStringLiteral("animationFactor")).toDouble();
    return true;
}

// Game Mode and Performance Presets used to keep their snapshot as two lines
// (blur and animation factor) outside the effects directory. Adopt those files
// once so an update while either effect was applied still restores the values.
bool loadLegacySnapshot(const QString& path, EffectsState& state) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QStringList lines = QString::fromUtf8(file.readAll()).split(QLatin1Char('\n'));
    if (lines.size() < 2)
        return false;
    const QString blur = lines.at(0).trimmed();
    if (blur != QStringLiteral("true") && blur != QStringLiteral("false"))
        return false;
    bool ok = false;
    const double animationFactor = lines.at(1).trimmed().toDouble(&ok);
    if (!ok)
        return false;
    state.blur = blur == QStringLiteral("true");
    state.animationFactor = animationFactor;
    return true;
}

void migrateLegacySnapshot(const QString& path, const QString& legacyPath) {
    if (!QFileInfo::exists(legacyPath))
        return;
    if (QFileInfo::exists(path)) {
        QFile::remove(legacyPath);
        return;
    }
    EffectsState legacy;
    if (!loadLegacySnapshot(legacyPath, legacy)) {
        QFile::remove(legacyPath);
        return;
    }
    if (saveSnapshot(path, legacy))
        QFile::remove(legacyPath);
}

} // namespace

DesktopPort::DesktopPort(QObject* parent)
    : DesktopPort(std::make_unique<KwinEffectsBackend>(), std::make_unique<KwinWorkspacesBackend>(),
          std::make_unique<KwinMonitorsBackend>(), std::make_unique<KwinWindowsBackend>(), defaultStateDir(), parent) {
    migrateLegacySnapshot(
        snapshotPath(QStringLiteral("gamemode")), defaultCacheDir() + QStringLiteral("/gamemode-state"));
    migrateLegacySnapshot(snapshotPath(QStringLiteral("performance")),
        QFileInfo(m_stateDir).dir().filePath(QStringLiteral("performance-presets-kwin")));
}

DesktopPort::DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend, QString stateDir, QObject* parent)
    : DesktopPort(std::move(effectsBackend), std::make_unique<KwinWorkspacesBackend>(),
          std::make_unique<KwinMonitorsBackend>(), std::make_unique<KwinWindowsBackend>(), std::move(stateDir),
          parent) {}

DesktopPort::DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend,
    std::unique_ptr<WorkspacesBackend> workspacesBackend, QString stateDir, QObject* parent)
    : DesktopPort(std::move(effectsBackend), std::move(workspacesBackend), std::make_unique<KwinMonitorsBackend>(),
          std::make_unique<KwinWindowsBackend>(), std::move(stateDir), parent) {}

DesktopPort::DesktopPort(std::unique_ptr<EffectsBackend> effectsBackend,
    std::unique_ptr<WorkspacesBackend> workspacesBackend, std::unique_ptr<MonitorsBackend> monitorsBackend,
    std::unique_ptr<WindowsBackend> windowsBackend, QString stateDir, QObject* parent)
    : QObject(parent)
    , m_backend(std::move(effectsBackend))
    , m_stateDir(std::move(stateDir))
    , m_workspaces(new WorkspacesPort(std::move(workspacesBackend), this))
    , m_monitors(new MonitorsPort(std::move(monitorsBackend), m_workspaces, this))
    , m_windows(new WindowsPort(std::move(windowsBackend), m_workspaces, m_monitors, this)) {}

DesktopPort::~DesktopPort() = default;

QString DesktopPort::snapshotPath(const QString& token) const {
    return m_stateDir + QLatin1Char('/') + token + QStringLiteral(".json");
}

bool DesktopPort::applyEffects(const QString& token, const QVariantMap& values) {
    const bool touchesBlur = values.contains(QStringLiteral("blur"));
    const bool touchesAnimations = values.contains(QStringLiteral("animations"));
    if (!isValidToken(token) || (!touchesBlur && !touchesAnimations))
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
    bool created = false;
    if (QFileInfo::exists(path)) {
        EffectsState existing;
        if (!loadSnapshot(path, existing)) {
            QFile::remove(path);
            created = true;
        }
    } else {
        created = true;
    }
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
    if (!isValidToken(token))
        return false;
    const QString path = snapshotPath(token);
    if (!QFileInfo::exists(path))
        return true;

    EffectsState snapshot;
    if (!loadSnapshot(path, snapshot)) {
        QFile::remove(path);
        return false;
    }
    if (!m_backend->write(snapshot))
        return false;

    QFile::remove(path);
    m_backend->reload();
    emit effectsChanged();
    return true;
}

bool DesktopPort::hasEffectsSnapshot(const QString& token) const {
    return isValidToken(token) && QFileInfo::exists(snapshotPath(token));
}

QVariantMap DesktopPort::effects() const {
    EffectsState state;
    if (!m_backend->read(state))
        return {};
    return {
        { QStringLiteral("blur"), state.blur },
        { QStringLiteral("animations"), state.animationFactor > 0.0 },
    };
}

} // namespace caelestia::port
