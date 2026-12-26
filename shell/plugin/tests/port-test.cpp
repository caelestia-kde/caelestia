#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QtTest>
#include <algorithm>
#include <memory>

#include "desktopport.hpp"
#include "effectsbackend.hpp"

namespace caelestia::port {

namespace {

class ScopedEnvironmentVariable {
public:
    ScopedEnvironmentVariable(const char* name, const QByteArray& value)
        : m_name(name)
        , m_hadValue(qEnvironmentVariableIsSet(name))
        , m_previous(qgetenv(name)) {
        qputenv(name, value);
    }

    ~ScopedEnvironmentVariable() {
        if (m_hadValue)
            qputenv(m_name, m_previous);
        else
            qunsetenv(m_name);
    }
    Q_DISABLE_COPY_MOVE(ScopedEnvironmentVariable)

private:
    const char* m_name;
    bool m_hadValue;
    QByteArray m_previous;
};

void writeFile(const QString& path, const QByteArray& contents) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
    QCOMPARE(file.write(contents), static_cast<qint64>(contents.size()));
    QVERIFY(file.flush());
}

} // namespace

class FakeEffectsBackend final : public EffectsBackend {
public:
    EffectsState state;
    bool failRead = false;
    bool failWrite = false;
    int reloads = 0;

    bool read(EffectsState& out) override {
        if (failRead)
            return false;
        out = state;
        return true;
    }

    bool write(const EffectsState& next) override {
        if (failWrite)
            return false;
        state = next;
        return true;
    }

    bool reload() override {
        ++reloads;
        return true;
    }
};

class FakeWorkspacesBackend final : public WorkspacesBackend {
public:
    QVariantList workspacesList = {
        QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-1") }, { QStringLiteral("name"), QStringLiteral("1") },
            { QStringLiteral("index"), 1 }, { QStringLiteral("active"), true } },
    };
    int activeIdValue = 1;
    QVariantMap activeByOutputMap;
    double swipeOffsetValue = 0.0;
    QVariantMap swipeOffsetByOutputMap;
    bool showingDesktopValue = false;
    QString trackerStatusValue = QStringLiteral("ok");
    QString trackerDetailValue;
    int trackerRefreshes = 0;
    QString lastSwitchId;
    QString lastSwitchOutput;

    QVariantList workspaces() override { return workspacesList; }

    int activeId() override { return activeIdValue; }

    QVariantMap activeByOutput() override { return activeByOutputMap; }

    double swipeOffset() override { return swipeOffsetValue; }

    QVariantMap swipeOffsetByOutput() override { return swipeOffsetByOutputMap; }

    bool showingDesktop() override { return showingDesktopValue; }

    QString trackerStatus() override { return trackerStatusValue; }

    QString trackerDetail() override { return trackerDetailValue; }

    void refreshTracker() override {
        ++trackerRefreshes;
        if (trackerStatusValue == lastTrackerStatus && trackerDetailValue == lastTrackerDetail)
            return;
        lastTrackerStatus = trackerStatusValue;
        lastTrackerDetail = trackerDetailValue;
        notifyTrackerChanged();
    }

    int indexForId(const QString& id) override {
        for (int i = 0; i < workspacesList.size(); ++i) {
            if (workspacesList.at(i).toMap().value(QStringLiteral("id")).toString() == id)
                return i + 1;
        }
        return -1;
    }

    QString uuidForIndex(int index) override {
        if (index < 1 || index > workspacesList.size())
            return {};
        return workspacesList.at(index - 1).toMap().value(QStringLiteral("id")).toString();
    }

    void switchTo(const QString& id, const QString& output) override {
        lastSwitchId = id;
        lastSwitchOutput = output;
        const int index = resolve(id);
        if (index > 0)
            setActiveIndex(index, output);
    }

    void createWorkspace(const QString& name) override {
        const int index = workspacesList.size() + 1;
        const QString id = QStringLiteral("ws-%1").arg(index);
        workspacesList.append(QVariantMap{ { QStringLiteral("id"), id },
            { QStringLiteral("name"), name.isEmpty() ? QString::number(index) : name },
            { QStringLiteral("index"), index }, { QStringLiteral("active"), false } });
        notifyChanged();
    }

    void removeWorkspace(const QString& id) override {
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

    void setDesktop(int desktopId) override { switchTo(QString::number(desktopId), QString()); }

    void nextDesktop() override {
        if (workspacesList.isEmpty())
            return;
        setActiveIndex(activeIdValue >= workspacesList.size() ? 1 : activeIdValue + 1, QString());
    }

    void previousDesktop() override {
        if (workspacesList.isEmpty())
            return;
        setActiveIndex(activeIdValue <= 1 ? workspacesList.size() : activeIdValue - 1, QString());
    }

    void setShowingDesktop(bool showing) override {
        showingDesktopValue = showing;
        notifyChanged();
    }

private:
    QString lastTrackerStatus = QStringLiteral("ok");
    QString lastTrackerDetail;

    int resolve(const QString& id) {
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

    void setActiveIndex(int index, const QString& output) {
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
};

class FakeMonitorsBackend final : public MonitorsBackend {
public:
    QVariantList monitorList;
    QString activeOutputValue;
    QString cursorOutput;
    QString focusedOutput;
    QStringList fullscreenList;
    QString lastActiveOutput;

    QVariantList monitors() override { return monitorList; }

    QString activeOutputName() override { return activeOutputValue; }

    void setActiveOutputName(const QString& outputName) override {
        lastActiveOutput = outputName;
        if (activeOutputValue == outputName)
            return;
        activeOutputValue = outputName;
        notifyActiveOutputNameChanged();
    }

    QString cursorOutputName() override { return cursorOutput; }

    QString focusedOutputName() override { return focusedOutput; }

    QStringList fullscreenOutputs() override { return fullscreenList; }

    void changeMonitors(const QVariantList& monitors) {
        monitorList = monitors;
        notifyMonitorsChanged();
    }

    void changeFullscreen(const QStringList& outputs) {
        fullscreenList = outputs;
        notifyFullscreenOutputsChanged();
    }
};

class FakeWindowsBackend final : public WindowsBackend {
public:
    QVariantMap activeWindowValue;
    QVariantMap lastActiveWindowValue;
    QVariantList windowListValue;
    QString pendingFocusValue;
    QString highlightedValue;
    QVariantList workspaceWindowsValue;
    QVariant lastWorkspaceValue;
    bool lastIncludeAll = false;

    QString lastFocus;
    QString lastClose;
    QString lastMinimize;
    QString lastRaise;
    QString lastProperty;
    bool lastPropertyEnable = false;
    QString lastDesktopAddress;
    int lastDesktopId = 0;
    QString lastOutputAddress;
    QString lastOutputName;
    QString lastFullscreenAddress;
    bool lastFullscreen = false;
    QString lastMaximizedAddress;
    bool lastMaximized = false;
    QString lastHighlight;
    int clearHighlightCalls = 0;
    QString lastMenuService;
    QString lastMenuObject;
    int lastMenuX = 0;
    int lastMenuY = 0;
    int lastMenuAction = 0;
    int refreshCalls = 0;

    QVariantMap activeWindow() override { return activeWindowValue; }

    QVariantMap lastActiveWindow() override { return lastActiveWindowValue; }

    QVariantList windowList() override { return windowListValue; }

    QString pendingFocusAddress() override { return pendingFocusValue; }

    QString highlightedAddress() override { return highlightedValue; }

    QVariantList windowsForWorkspace(const QVariant& workspace, bool includeAll) override {
        lastWorkspaceValue = workspace;
        lastIncludeAll = includeAll;
        return workspaceWindowsValue;
    }

    void focusWindow(const QString& address) override { lastFocus = address; }

    void closeWindow(const QString& address) override { lastClose = address; }

    void minimizeWindow(const QString& address) override { lastMinimize = address; }

    void maximizeWindow(const QString& address, bool, bool) override { lastMaximizedAddress = address; }

    void raiseWindow(const QString& address) override { lastRaise = address; }

    void setWindowProperty(const QString& address, const QString& property, bool enable) override {
        lastFocus = address;
        lastProperty = property;
        lastPropertyEnable = enable;
    }

    void setWindowDesktop(const QString& address, int desktopId) override {
        lastDesktopAddress = address;
        lastDesktopId = desktopId;
    }

    void sendToOutput(const QString& address, const QString& outputName) override {
        lastOutputAddress = address;
        lastOutputName = outputName;
    }

    void setFullscreen(const QString& address, bool fullscreen) override {
        lastFullscreenAddress = address;
        lastFullscreen = fullscreen;
    }

    void setMaximized(const QString& address, bool maximized) override {
        lastMaximizedAddress = address;
        lastMaximized = maximized;
    }

    void highlightWindow(const QString& address) override { lastHighlight = address; }

    void clearHighlight() override { ++clearHighlightCalls; }

    void showAppMenu(const QString& service, const QString& objectPath, int x, int y, int actionId) override {
        lastMenuService = service;
        lastMenuObject = objectPath;
        lastMenuX = x;
        lastMenuY = y;
        lastMenuAction = actionId;
    }

    void refreshWindows() override { ++refreshCalls; }
};

class PortTest : public QObject {
    Q_OBJECT

private slots:

    void applyCapturesOriginalAndRestoreReturnsIt() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->state = { true, 1.0 };
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(port.applyEffects(QStringLiteral("gamemode"), {
                                                                  { QStringLiteral("blur"), false },
                                                                  { QStringLiteral("animations"), false },
                                                              }));
        QCOMPARE(fake->state.blur, false);
        QCOMPARE(fake->state.animationFactor, 0.0);
        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("gamemode")));
        QVERIFY(fake->reloads >= 1);

        QVERIFY(port.restoreEffects(QStringLiteral("gamemode")));
        QCOMPARE(fake->state.blur, true);
        QCOMPARE(fake->state.animationFactor, 1.0);
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("gamemode")));
        QVERIFY(fake->reloads >= 2);
    }

    void secondApplyKeepsTheFirstSnapshot() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->state = { true, 1.0 };
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(port.applyEffects(QStringLiteral("preset"), { { QStringLiteral("blur"), false } }));
        QVERIFY(port.applyEffects(QStringLiteral("preset"), { { QStringLiteral("animations"), false } }));
        QCOMPARE(fake->state.blur, false);
        QCOMPARE(fake->state.animationFactor, 0.0);

        QVERIFY(port.restoreEffects(QStringLiteral("preset")));
        QCOMPARE(fake->state.blur, true);
        QCOMPARE(fake->state.animationFactor, 1.0);
    }

    void failedWriteDoesNotLeaveANewSnapshot() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->failWrite = true;
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(!port.applyEffects(QStringLiteral("gamemode"), { { QStringLiteral("blur"), false } }));
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("gamemode")));
    }

    void failedRestoreKeepsTheSnapshot() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->state = { true, 1.0 };
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(port.applyEffects(QStringLiteral("gamemode"), { { QStringLiteral("blur"), false } }));
        fake->failWrite = true;
        QVERIFY(!port.restoreEffects(QStringLiteral("gamemode")));
        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("gamemode")));
    }

    void corruptSnapshotIsDiscardedOnRestore() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        DesktopPort port(std::move(backend), stateDir.path());
        writeFile(QDir(stateDir.path()).filePath(QStringLiteral("gamemode.json")), QByteArrayLiteral("{broken"));

        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("gamemode")));
        QVERIFY(!port.restoreEffects(QStringLiteral("gamemode")));
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("gamemode")));
    }

    void corruptSnapshotIsReplacedByANewApply() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->state = { true, 1.0 };
        DesktopPort port(std::move(backend), stateDir.path());
        writeFile(QDir(stateDir.path()).filePath(QStringLiteral("gamemode.json")), QByteArrayLiteral("{broken"));

        QVERIFY(port.applyEffects(QStringLiteral("gamemode"), { { QStringLiteral("blur"), false } }));
        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("gamemode")));
        QCOMPARE(fake->state.blur, false);

        QVERIFY(port.restoreEffects(QStringLiteral("gamemode")));
        QCOMPARE(fake->state.blur, true);
        QCOMPARE(fake->state.animationFactor, 1.0);
    }

    void legacySnapshotsAreAdoptedAndRemoved() {
        QTemporaryDir configDir;
        QTemporaryDir stateDir;
        QTemporaryDir cacheDir;
        QVERIFY(configDir.isValid());
        QVERIFY(stateDir.isValid());
        QVERIFY(cacheDir.isValid());

        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        ScopedEnvironmentVariable stateHome("XDG_STATE_HOME", stateDir.path().toUtf8());
        ScopedEnvironmentVariable cacheHome("XDG_CACHE_HOME", cacheDir.path().toUtf8());

        const QString gameLegacy = cacheDir.path() + QStringLiteral("/caelestia/gamemode-state");
        const QString presetLegacy = stateDir.path() + QStringLiteral("/caelestia/performance-presets-kwin");
        writeFile(gameLegacy, QByteArrayLiteral("true\n0.25\n"));
        writeFile(presetLegacy, QByteArrayLiteral("false\n0.5\n"));

        DesktopPort port;

        QVERIFY(!QFileInfo::exists(gameLegacy));
        QVERIFY(!QFileInfo::exists(presetLegacy));
        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("gamemode")));
        QVERIFY(port.hasEffectsSnapshot(QStringLiteral("performance")));

        KwinEffectsBackend reader;
        EffectsState restored;
        QVERIFY(port.restoreEffects(QStringLiteral("gamemode")));
        QVERIFY(reader.read(restored));
        QCOMPARE(restored.blur, true);
        QCOMPARE(restored.animationFactor, 0.25);

        QVERIFY(port.restoreEffects(QStringLiteral("performance")));
        QVERIFY(reader.read(restored));
        QCOMPARE(restored.blur, false);
        QCOMPARE(restored.animationFactor, 0.5);
    }

    void corruptLegacySnapshotIsDiscarded() {
        QTemporaryDir stateDir;
        QTemporaryDir cacheDir;
        QVERIFY(stateDir.isValid());
        QVERIFY(cacheDir.isValid());

        ScopedEnvironmentVariable stateHome("XDG_STATE_HOME", stateDir.path().toUtf8());
        ScopedEnvironmentVariable cacheHome("XDG_CACHE_HOME", cacheDir.path().toUtf8());
        const QString legacy = cacheDir.path() + QStringLiteral("/caelestia/gamemode-state");
        writeFile(legacy, QByteArrayLiteral("not-a-snapshot"));

        DesktopPort port;

        QVERIFY(!QFileInfo::exists(legacy));
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("gamemode")));
    }

    void failedReadDoesNotCreateASnapshot() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->failRead = true;
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(!port.applyEffects(QStringLiteral("gamemode"), { { QStringLiteral("blur"), false } }));
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("gamemode")));
    }

    void invalidTokensAreRejected() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());
        DesktopPort port(std::make_unique<FakeEffectsBackend>(), stateDir.path());

        QVERIFY(!port.applyEffects(QStringLiteral("../escape"), { { QStringLiteral("blur"), false } }));
        QVERIFY(!port.restoreEffects(QStringLiteral("")));
        QVERIFY(!port.hasEffectsSnapshot(QStringLiteral("../escape")));
    }

    void currentEffectsUseNamedValues() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeEffectsBackend>();
        auto* fake = backend.get();
        fake->state = { false, 0.0 };
        DesktopPort port(std::move(backend), stateDir.path());

        const QVariantMap values = port.effects();
        QCOMPARE(values.value(QStringLiteral("blur")).toBool(), false);
        QCOMPARE(values.value(QStringLiteral("animations")).toBool(), false);
    }

    void kwinAdapterReadsWritesAndRestores() {
        QTemporaryDir configDir;
        QTemporaryDir stateDir;
        QVERIFY(configDir.isValid());
        QVERIFY(stateDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        ScopedEnvironmentVariable stateHome("XDG_STATE_HOME", stateDir.path().toUtf8());

        auto backend = std::make_unique<KwinEffectsBackend>();
        DesktopPort port(std::move(backend), stateDir.path());

        QVERIFY(port.applyEffects(QStringLiteral("performance"), {
                                                                     { QStringLiteral("blur"), false },
                                                                     { QStringLiteral("animations"), false },
                                                                 }));

        EffectsState applied;
        KwinEffectsBackend reader;
        QVERIFY(reader.read(applied));
        QCOMPARE(applied.blur, false);
        QCOMPARE(applied.animationFactor, 0.0);

        QVERIFY(port.restoreEffects(QStringLiteral("performance")));
        EffectsState restored;
        QVERIFY(reader.read(restored));
        QCOMPARE(restored.blur, true);
        QCOMPARE(restored.animationFactor, 1.0);
    }

    void kwinAdapterReportsWriteFailure() {
        QTemporaryDir rootDir;
        QVERIFY(rootDir.isValid());
        const QString blocker = rootDir.path() + QStringLiteral("/blocker");
        writeFile(blocker, QByteArrayLiteral("not a directory"));
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", (blocker + QStringLiteral("/config")).toUtf8());

        KwinEffectsBackend backend;

        QVERIFY(!backend.write({ false, 0.0 }));
    }

    void workspacesPortExposesStateAndActions() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeWorkspacesBackend>();
        auto* fake = backend.get();
        fake->workspacesList = {
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-1") },
                { QStringLiteral("name"), QStringLiteral("1") }, { QStringLiteral("index"), 1 },
                { QStringLiteral("active"), true } },
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-2") },
                { QStringLiteral("name"), QStringLiteral("2") }, { QStringLiteral("index"), 2 },
                { QStringLiteral("active"), false } },
        };
        fake->activeIdValue = 1;
        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(backend), stateDir.path());
        auto* workspaces = port.workspaces();
        QVERIFY(workspaces);

        QCOMPARE(workspaces->list().size(), 2);
        QCOMPARE(workspaces->activeId(), 1);
        QCOMPARE(workspaces->activeWorkspaceFor(QStringLiteral("HDMI-1")), 1);
        QCOMPARE(workspaces->activeWorkspaceUuidFor(QStringLiteral("HDMI-1")), QStringLiteral("ws-1"));

        QSignalSpy activeSpy(workspaces, &WorkspacesPort::activeIdChanged);
        QSignalSpy listSpy(workspaces, &WorkspacesPort::listChanged);
        workspaces->switchTo(QStringLiteral("ws-2"), QStringLiteral("HDMI-1"));
        QCOMPARE(fake->lastSwitchId, QStringLiteral("ws-2"));
        QCOMPARE(fake->lastSwitchOutput, QStringLiteral("HDMI-1"));
        QCOMPARE(workspaces->activeId(), 2);
        QCOMPARE(workspaces->activeWorkspaceFor(QStringLiteral("HDMI-1")), 2);
        QVERIFY(workspaces->workspaceOnOtherScreen(2, QStringLiteral("DP-1")));
        QVERIFY(activeSpy.count() >= 1);
        QVERIFY(listSpy.count() >= 1);

        workspaces->createWorkspace(QStringLiteral("Work"));
        QCOMPARE(workspaces->list().size(), 3);
        QCOMPARE(workspaces->indexForId(QStringLiteral("ws-3")), 3);
        QCOMPARE(workspaces->uuidForIndex(3), QStringLiteral("ws-3"));

        workspaces->setShowingDesktop(true);
        QVERIFY(workspaces->showingDesktop());
        workspaces->nextDesktop();
        QCOMPARE(workspaces->activeId(), 3);
        workspaces->previousDesktop();
        QCOMPARE(workspaces->activeId(), 2);

        workspaces->removeWorkspace(QStringLiteral("ws-3"));
        QCOMPARE(workspaces->list().size(), 2);
    }

    void workspacesPortExposesTrackerStatus() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeWorkspacesBackend>();
        auto* fake = backend.get();
        fake->trackerStatusValue = QStringLiteral("missing");
        fake->trackerDetailValue = QStringLiteral("not registered by KWin");
        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(backend), stateDir.path());
        auto* workspaces = port.workspaces();
        QVERIFY(workspaces);

        QCOMPARE(workspaces->trackerStatus(), QStringLiteral("missing"));
        QCOMPARE(workspaces->trackerDetail(), QStringLiteral("not registered by KWin"));

        QSignalSpy trackerSpy(workspaces, &WorkspacesPort::trackerChanged);
        workspaces->refreshTracker();
        QCOMPARE(fake->trackerRefreshes, 1);
        QCOMPARE(trackerSpy.count(), 1);

        fake->trackerStatusValue = QStringLiteral("ok");
        fake->trackerDetailValue.clear();
        workspaces->refreshTracker();
        QCOMPARE(workspaces->trackerStatus(), QStringLiteral("ok"));
        QVERIFY(workspaces->trackerDetail().isEmpty());
        QCOMPARE(trackerSpy.count(), 2);
    }

    void monitorsPortExposesOutputsAndFullscreen() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto workspacesBackend = std::make_unique<FakeWorkspacesBackend>();
        auto* workspaces = workspacesBackend.get();
        workspaces->workspacesList = {
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-1") },
                { QStringLiteral("name"), QStringLiteral("1") }, { QStringLiteral("index"), 1 },
                { QStringLiteral("active"), true } },
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-2") },
                { QStringLiteral("name"), QStringLiteral("2") }, { QStringLiteral("index"), 2 },
                { QStringLiteral("active"), false } },
        };
        workspaces->activeIdValue = 1;
        workspaces->activeByOutputMap.insert(QStringLiteral("HDMI-1"), 2);

        auto monitorsBackend = std::make_unique<FakeMonitorsBackend>();
        auto* fake = monitorsBackend.get();
        fake->monitorList = {
            QVariantMap{ { QStringLiteral("id"), 0 }, { QStringLiteral("name"), QStringLiteral("DP-1") },
                { QStringLiteral("focused"), false }, { QStringLiteral("scale"), 1.5 } },
            QVariantMap{ { QStringLiteral("id"), 1 }, { QStringLiteral("name"), QStringLiteral("HDMI-1") },
                { QStringLiteral("focused"), true }, { QStringLiteral("scale"), 1.0 } },
        };
        fake->focusedOutput = QStringLiteral("HDMI-1");
        fake->cursorOutput = QStringLiteral("DP-1");
        fake->fullscreenList = { QStringLiteral("HDMI-1") };

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(workspacesBackend),
            std::move(monitorsBackend), std::make_unique<FakeWindowsBackend>(), stateDir.path());
        auto* monitors = port.monitors();
        QVERIFY(monitors);

        QCOMPARE(monitors->count(), 2);
        QCOMPARE(monitors->focusedName(), QStringLiteral("HDMI-1"));
        QCOMPARE(monitors->focused().value(QStringLiteral("scale")).toDouble(), 1.0);
        QCOMPARE(monitors->list()
                     .at(1)
                     .toMap()
                     .value(QStringLiteral("activeWorkspace"))
                     .toMap()
                     .value(QStringLiteral("id"))
                     .toString(),
            QStringLiteral("ws-2"));
        QCOMPARE(monitors->forScreen(QStringLiteral("DP-1")).value(QStringLiteral("scale")).toDouble(), 1.5);
        QVERIFY(monitors->forScreen(QStringLiteral("missing")).isEmpty());
        QVERIFY(monitors->hasScreen(QStringLiteral("DP-1")));
        QVERIFY(!monitors->hasScreen(QStringLiteral("missing")));
        QCOMPARE(monitors->cursorOutputName(), QStringLiteral("DP-1"));
        QCOMPARE(monitors->fullscreenOutputs().join(QLatin1Char(',')), QStringLiteral("HDMI-1"));
        QVERIFY(monitors->hasFullscreen());
        QVERIFY(monitors->hasFullscreenOn(QStringLiteral("HDMI-1")));
        QVERIFY(!monitors->hasFullscreenOn(QStringLiteral("DP-1")));
        QVERIFY(monitors->hasFullscreenOn(QString()));

        QSignalSpy activeSpy(monitors, &MonitorsPort::activeOutputNameChanged);
        monitors->setActiveOutputName(QStringLiteral("DP-1"));
        QCOMPARE(fake->lastActiveOutput, QStringLiteral("DP-1"));
        QCOMPARE(activeSpy.count(), 1);

        QSignalSpy listSpy(monitors, &MonitorsPort::listChanged);
        QSignalSpy focusedSpy(monitors, &MonitorsPort::focusedChanged);
        fake->changeMonitors(QVariantList{});
        QVERIFY(listSpy.count() >= 1);
        QVERIFY(focusedSpy.count() >= 1);
    }

    void windowsPortExposesStateQueriesAndActions() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto workspacesBackend = std::make_unique<FakeWorkspacesBackend>();
        auto* workspaces = workspacesBackend.get();
        workspaces->workspacesList = {
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-1") },
                { QStringLiteral("name"), QStringLiteral("1") }, { QStringLiteral("index"), 1 },
                { QStringLiteral("active"), true } },
            QVariantMap{ { QStringLiteral("id"), QStringLiteral("ws-2") },
                { QStringLiteral("name"), QStringLiteral("2") }, { QStringLiteral("index"), 2 },
                { QStringLiteral("active"), false } },
        };

        auto monitorsBackend = std::make_unique<FakeMonitorsBackend>();
        monitorsBackend->monitorList = {
            QVariantMap{ { QStringLiteral("id"), 0 }, { QStringLiteral("name"), QStringLiteral("DP-1") } },
            QVariantMap{ { QStringLiteral("id"), 1 }, { QStringLiteral("name"), QStringLiteral("HDMI-1") } },
        };
        monitorsBackend->focusedOutput = QStringLiteral("DP-1");

        auto windowsBackend = std::make_unique<FakeWindowsBackend>();
        auto* fake = windowsBackend.get();
        const QVariantMap first = { { QStringLiteral("address"), QStringLiteral("a1") },
            { QStringLiteral("class"), QStringLiteral("firefox") },
            { QStringLiteral("output"), QStringLiteral("DP-1") }, { QStringLiteral("minimized"), false },
            { QStringLiteral("maximized"), false }, { QStringLiteral("fullscreen"), false }, { QStringLiteral("x"), 0 },
            { QStringLiteral("y"), 0 }, { QStringLiteral("width"), 100 }, { QStringLiteral("height"), 100 },
            { QStringLiteral("workspace"),
                QVariantMap{ { QStringLiteral("id"), 1 }, { QStringLiteral("uuid"), QStringLiteral("ws-1") } } } };
        const QVariantMap second = { { QStringLiteral("address"), QStringLiteral("a2") },
            { QStringLiteral("class"), QStringLiteral("org.kde.konsole") },
            { QStringLiteral("output"), QStringLiteral("HDMI-1") }, { QStringLiteral("minimized"), false },
            { QStringLiteral("maximized"), false }, { QStringLiteral("fullscreen"), false },
            { QStringLiteral("x"), 200 }, { QStringLiteral("y"), 0 }, { QStringLiteral("width"), 100 },
            { QStringLiteral("height"), 100 },
            { QStringLiteral("workspace"),
                QVariantMap{ { QStringLiteral("id"), 2 }, { QStringLiteral("uuid"), QStringLiteral("ws-2") } } } };
        fake->activeWindowValue = first;
        fake->lastActiveWindowValue = second;
        fake->windowListValue = { first, second };
        fake->workspaceWindowsValue = { first };

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(workspacesBackend),
            std::move(monitorsBackend), std::move(windowsBackend), stateDir.path());
        auto* windows = port.windows();
        QVERIFY(windows);

        QCOMPARE(windows->activeWindow().value(QStringLiteral("address")).toString(), QStringLiteral("a1"));
        QCOMPARE(windows->lastActiveWindow().value(QStringLiteral("address")).toString(), QStringLiteral("a2"));
        QCOMPARE(windows->windowList().size(), 2);
        QCOMPARE(windows->windowsForWorkspace(QStringLiteral("ws-2"), false).size(), 1);
        QCOMPARE(fake->lastWorkspaceValue.toString(), QStringLiteral("ws-2"));
        QCOMPARE(fake->lastIncludeAll, false);

        QVERIFY(windows->isWindowOnWorkspace(first, 1, true));
        QVERIFY(!windows->isWindowOnWorkspace(first, 2, true));
        QVERIFY(windows->isWindowOnWorkspace(first, QStringLiteral("ws-1"), true));
        QVERIFY(windows->filterWindows(fake->windowListValue, 1, QStringLiteral("DP-1"), false).size() == 1);
        QCOMPARE(windows->openedApp(QStringLiteral("DP-1")).toMap().value(QStringLiteral("address")).toString(),
            QStringLiteral("a1"));

        QVERIFY(windows->classNamesApp(QStringLiteral("firefox"), QStringList{ QStringLiteral("firefox.desktop") }));
        QVERIFY(!windows->classNamesApp(QStringLiteral("steam_app_1"), QStringList{ QStringLiteral("steam_app_2") }));
        QVERIFY(windows->windowMatchesApp(first, QStringList{ QStringLiteral("firefox") }));
        QVERIFY(windows->isXwaylandVideoBridge(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("org.kde.xwaylandvideobridge") } }));
        QVERIFY(windows->isIgnoredWindow(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("quickshell") } }, QVariant()));
        QVERIFY(windows->isIgnoredWindow(QVariantMap{ { QStringLiteral("class"), QStringLiteral("foo") },
                                             { QStringLiteral("tags"), QStringLiteral("hide_in_bar*") } },
            QStringList{ QStringLiteral("hide_in_bar") }));

        windows->focusWindow(QStringLiteral("a1"));
        windows->closeWindow(QStringLiteral("a2"));
        windows->minimizeWindow(QStringLiteral("a1"));
        windows->maximizeWindow(QStringLiteral("a1"), true, false);
        windows->raiseWindow(QStringLiteral("a2"));
        windows->setWindowDesktop(QStringLiteral("a1"), 2);
        windows->sendToOutput(QStringLiteral("a2"), QStringLiteral("DP-1"));
        windows->setFullscreen(QStringLiteral("a1"), true);
        windows->setMaximized(QStringLiteral("a2"), true);
        windows->highlightWindow(QStringLiteral("a1"));
        windows->clearHighlight();
        windows->showAppMenu(QStringLiteral("svc"), QStringLiteral("/Menu"), 10, 20, 3);
        windows->refreshWindows();

        QCOMPARE(fake->lastFocus, QStringLiteral("a1"));
        QCOMPARE(fake->lastClose, QStringLiteral("a2"));
        QCOMPARE(fake->lastMinimize, QStringLiteral("a1"));
        QCOMPARE(fake->lastRaise, QStringLiteral("a2"));
        QCOMPARE(fake->lastDesktopAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastDesktopId, 2);
        QCOMPARE(fake->lastOutputAddress, QStringLiteral("a2"));
        QCOMPARE(fake->lastOutputName, QStringLiteral("DP-1"));
        QCOMPARE(fake->lastFullscreenAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastFullscreen, true);
        QCOMPARE(fake->lastMaximized, true);
        QCOMPARE(fake->lastHighlight, QStringLiteral("a1"));
        QCOMPARE(fake->clearHighlightCalls, 1);
        QCOMPARE(fake->lastMenuService, QStringLiteral("svc"));
        QCOMPARE(fake->lastMenuObject, QStringLiteral("/Menu"));
        QCOMPARE(fake->lastMenuX, 10);
        QCOMPARE(fake->lastMenuY, 20);
        QCOMPARE(fake->lastMenuAction, 3);
        QCOMPARE(fake->refreshCalls, 1);
    }
};

} // namespace caelestia::port

QTEST_MAIN(caelestia::port::PortTest)
#include "port-test.moc"
