#include <qjsengine.h>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QtTest>
#include <algorithm>
#include <memory>

#include "desktopport.hpp"
#include "effectsbackend.hpp"
#include "kwinwindowactions.hpp"
#include "minimizegeometrysurface.hpp"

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

void writeTrackerConfig(const QTemporaryDir& configDir, bool enabled) {
    writeFile(QDir(configDir.path()).filePath(QStringLiteral("kwinrc")),
        enabled ? QByteArrayLiteral("[Plugins]\nkwin_workspace_trackerEnabled=true\n")
                : QByteArrayLiteral("[Plugins]\nkwin_workspace_trackerEnabled=false\n"));
}

struct FakeTracker {
    TrackerOps ops;
    bool connected = true;
    bool registered = false;
    bool loadRegisters = false;
    QString installedVersion;
    QString runningVersion;
    int introspects = 0;
    int loads = 0;

    FakeTracker() {
        ops.busConnected = [this] {
            return connected;
        };
        ops.introspect = [this](QObject*, std::function<void(bool)> done) {
            ++introspects;
            done(registered);
        };
        ops.loadEffect = [this](QObject*, std::function<void()> done) {
            ++loads;
            registered = loadRegisters;
            done();
        };
        ops.installedVersion = [this] {
            return installedVersion;
        };
        ops.runningVersion = [this] {
            return runningVersion;
        };
    }
};

} // namespace

class FakeEffectsBackend final : public EffectsBackend {
public:
    EffectsState state;
    bool failRead = false;
    bool failWrite = false;
    int reloads = 0;

    bool read(EffectsState& out) const override {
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

    void updateSwipeOffset(double offset) {
        const bool changed = !qFuzzyCompare(swipeOffsetValue + 1.0, offset + 1.0);
        swipeOffsetValue = offset;
        if (changed)
            notifySwipeOffsetChanged();
    }

    void updateSwipeOffsetByOutput(const QVariantMap& offsets) {
        if (swipeOffsetByOutputMap == offsets)
            return;
        swipeOffsetByOutputMap = offsets;
        notifySwipeOffsetByOutputChanged();
    }

    void updateActiveByOutput(const QVariantMap& map) {
        if (activeByOutputMap == map)
            return;
        activeByOutputMap = map;
        notifyActiveByOutputChanged();
    }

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
        notifyListChanged();
    }

    void removeWorkspace(const QString& id) override {
        const int index = resolve(id);
        if (index <= 0)
            return;
        const int previousActiveId = activeIdValue;
        workspacesList.removeAt(index - 1);
        for (int i = 0; i < workspacesList.size(); ++i) {
            QVariantMap ws = workspacesList.at(i).toMap();
            ws.insert(QStringLiteral("index"), i + 1);
            workspacesList[i] = ws;
        }
        activeIdValue = std::min(activeIdValue, static_cast<int>(workspacesList.size()));
        if (activeIdValue < 1 && !workspacesList.isEmpty())
            activeIdValue = 1;
        if (activeIdValue != previousActiveId)
            notifyActiveIdChanged();
        notifyListChanged();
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
        if (showingDesktopValue == showing)
            return;
        showingDesktopValue = showing;
        notifyShowingDesktopChanged();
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
        const bool activeChanged = activeIdValue != index;
        activeIdValue = index;
        for (int i = 0; i < workspacesList.size(); ++i) {
            QVariantMap ws = workspacesList.at(i).toMap();
            ws.insert(QStringLiteral("active"), i + 1 == index);
            workspacesList[i] = ws;
        }
        bool outputChanged = false;
        if (!output.isEmpty() && activeByOutputMap.value(output).toInt() != index) {
            activeByOutputMap.insert(output, index);
            outputChanged = true;
        }
        if (outputChanged)
            notifyActiveByOutputChanged();
        if (activeChanged)
            notifyActiveIdChanged();
        notifyListChanged();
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
    QString lastPropertyAddress;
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
    QString lastMoveAddress;
    QString lastResizeAddress;
    QString lastHighlight;
    int clearHighlightCalls = 0;
    QString lastMenuService;
    QString lastMenuObject;
    int lastMenuX = 0;
    int lastMenuY = 0;
    int lastMenuAction = 0;
    int refreshCalls = 0;

    QObject* lastGeometryAnchor = nullptr;
    QString lastGeometryAddress;
    int lastGeometryX = 0;
    int lastGeometryY = 0;
    int lastGeometryWidth = 0;
    int lastGeometryHeight = 0;
    int setMinimizeGeometryCalls = 0;

    QObject* lastClearGeometryAnchor = nullptr;
    QString lastClearGeometryAddress;
    int clearMinimizeGeometryCalls = 0;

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
        lastPropertyAddress = address;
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

    void requestMove(const QString& address) override { lastMoveAddress = address; }

    void requestResize(const QString& address) override { lastResizeAddress = address; }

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

    void setMinimizeGeometry(QObject* anchor, const QString& address, int x, int y, int width, int height) override {
        ++setMinimizeGeometryCalls;
        lastGeometryAnchor = anchor;
        lastGeometryAddress = address;
        lastGeometryX = x;
        lastGeometryY = y;
        lastGeometryWidth = width;
        lastGeometryHeight = height;
    }

    void clearMinimizeGeometry(QObject* anchor, const QString& address) override {
        ++clearMinimizeGeometryCalls;
        lastClearGeometryAnchor = anchor;
        lastClearGeometryAddress = address;
    }
};

class FakeKeyboardBackend final : public KeyboardBackend {
public:
    QVariantList layoutList;
    int activeIndexValue = -1;
    bool capsValue = false;
    bool numValue = false;
    bool startedValue = false;
    int startCalls = 0;
    int refreshCalls = 0;
    int switchCalls = 0;
    int lastSwitch = -1;

    QVariantList layouts() override { return layoutList; }

    int activeIndex() override { return activeIndexValue; }

    bool capsLock() override { return capsValue; }

    bool numLock() override { return numValue; }

    bool started() override { return startedValue; }

    void start() override {
        ++startCalls;
        if (startedValue)
            return;
        startedValue = true;
        notifyStartedChanged();
    }

    void refresh() override { ++refreshCalls; }

    void switchTo(int index) override {
        ++switchCalls;
        lastSwitch = index;
    }

    void setLayouts(const QVariantList& items, int active) {
        layoutList = items;
        notifyLayoutsChanged();
        if (activeIndexValue != active) {
            activeIndexValue = active;
            notifyActiveIndexChanged();
        }
    }

    void setCaps(bool value) {
        if (capsValue == value)
            return;
        capsValue = value;
        notifyCapsLockChanged();
    }

    void setNum(bool value) {
        if (numValue == value)
            return;
        numValue = value;
        notifyNumLockChanged();
    }
};

class FakeShortcutsBackend final : public ShortcutsBackend {
public:
    QVariantList keybindsValue;
    bool initializedValue = true;
    QVariantList queryValue;
    QString getKeyValue;
    QString collisionValue;
    QString partCollisionValue;
    QHash<int, QVariantMap> registered;
    int nextId = 1;
    int loadCalls = 0;
    int setKeyCalls = 0;
    int resetCalls = 0;
    int registerCalls = 0;
    int updateCalls = 0;
    int unregisterCalls = 0;
    int activateCalls = 0;
    bool blockCalls = false;
    bool lastBlocked = false;
    QString lastSetName;
    QString lastSetKey;
    QString lastAction;

    QVariantList keybinds() override { return keybindsValue; }

    bool initialized() override { return initializedValue; }

    void load() override { ++loadCalls; }

    void setKey(const QString& name, const QString& key) override {
        ++setKeyCalls;
        lastSetName = name;
        lastSetKey = key;
    }

    void resetKey(const QString&) override { ++resetCalls; }

    QString getKey(const QString&) override { return getKeyValue; }

    QVariantList query(const QString&, bool) override { return queryValue; }

    QString getKeyCollision(const QString&) override { return collisionValue; }

    QString getKeyCollisionForPart(const QString&, const QString&) override { return partCollisionValue; }

    QString collisionForKey(const QString&) override { return collisionValue; }

    int registerShortcut(const QString& name, const QString& description, const QString& key) override {
        ++registerCalls;
        const int id = nextId++;
        registered.insert(id, QVariantMap{ { QStringLiteral("name"), name },
                                  { QStringLiteral("description"), description }, { QStringLiteral("key"), key } });
        return id;
    }

    void updateShortcut(int id, const QString& name, const QString& description, const QString& key) override {
        ++updateCalls;
        registered.insert(id, QVariantMap{ { QStringLiteral("name"), name },
                                  { QStringLiteral("description"), description }, { QStringLiteral("key"), key } });
    }

    void unregisterShortcut(int id) override {
        ++unregisterCalls;
        registered.remove(id);
    }

    void activate(const QString& action) override {
        ++activateCalls;
        lastAction = action;
    }

    void blockGlobalShortcuts(bool blocked) override {
        blockCalls = true;
        lastBlocked = blocked;
        notifyGlobalShortcutsBlockedChanged(blocked);
    }

    void fireActivated(int id) { notifyShortcutActivated(id); }

    void fireKeybindsChanged() { notifyKeybindsChanged(); }

    void fireLoaded() { notifyLoaded(); }

    void fireInitializedChanged() { notifyInitializedChanged(); }
};

class FakeCompositorBackend final : public CompositorBackend {
public:
    QString desktopNameValue = QStringLiteral("KDE");
    bool isKdeValue = true;
    QStringList effectsValue;
    QStringList refreshedEffects;
    bool betterBlurValue = false;
    int refreshCalls = 0;
    int setEffectCalls = 0;
    QString lastEffectName;
    bool lastEffectLoaded = false;
    int reconfigureCalls = 0;
    int magicLampCalls = 0;
    bool lastMagicLamp = false;
    int highlightCalls = 0;
    bool lastHighlight = false;
    int desktopOnlyCalls = 0;
    bool lastDesktopOnly = false;
    int allScreensCalls = 0;
    bool lastAllScreens = false;
    int showMinimizedCalls = 0;
    bool lastShowMinimized = false;
    int runScriptCalls = 0;
    QString lastScriptPath;
    QString lastScriptBody;

    QString desktopName() const override { return desktopNameValue; }

    bool isKde() const override { return isKdeValue; }

    QStringList loadedEffects() const override { return effectsValue; }

    void refreshEffects() override {
        ++refreshCalls;
        if (effectsValue != refreshedEffects) {
            effectsValue = refreshedEffects;
            notifyLoadedEffectsChanged();
        }
    }

    bool setEffectLoaded(const QString& name, bool loaded) override {
        ++setEffectCalls;
        lastEffectName = name;
        lastEffectLoaded = loaded;
        return true;
    }

    bool reconfigure() override {
        ++reconfigureCalls;
        return true;
    }

    bool betterBlurDxEnabled() const override { return betterBlurValue; }

    bool setMagicLampEnabled(bool enabled) override {
        ++magicLampCalls;
        lastMagicLamp = enabled;
        return true;
    }

    bool setTabBoxHighlightWindows(bool enabled) override {
        ++highlightCalls;
        lastHighlight = enabled;
        return true;
    }

    bool setTabBoxCurrentDesktopOnly(bool enabled) override {
        ++desktopOnlyCalls;
        lastDesktopOnly = enabled;
        return true;
    }

    bool setTabBoxAllScreens(bool enabled) override {
        ++allScreensCalls;
        lastAllScreens = enabled;
        return true;
    }

    bool setTabBoxShowMinimized(bool enabled) override {
        ++showMinimizedCalls;
        lastShowMinimized = enabled;
        return true;
    }

    bool runScript(const QString& path, const QString& body) override {
        ++runScriptCalls;
        lastScriptPath = path;
        lastScriptBody = body;
        return true;
    }

    void fireScriptFinished(bool ok) { notifyScriptFinished(ok); }
};

class FakeDesktopSettingsBackend final : public DesktopSettingsBackend {
public:
    QString displayValue;
    QString wallpaperValue;
    QString providerValue;
    bool faceAuthValue = false;
    int displayWrites = 0;
    int wallpaperWrites = 0;
    int faceAuthWrites = 0;
    int providerWrites = 0;
    int plasmaWrites = 0;
    QString lastPlasmaWallpaper;

    QString lockScreenDisplay() const override { return displayValue; }

    bool setLockScreenDisplay(const QString& value) override {
        ++displayWrites;
        displayValue = value;
        return true;
    }

    QString lockScreenWallpaper() const override { return wallpaperValue; }

    bool setLockScreenWallpaper(const QString& path) override {
        ++wallpaperWrites;
        wallpaperValue = path;
        return true;
    }

    bool setFaceAuthEnabled(bool enabled) override {
        ++faceAuthWrites;
        faceAuthValue = enabled;
        return true;
    }

    QString webSearchProvider() const override { return providerValue; }

    bool setWebSearchProvider(const QString& id) override {
        ++providerWrites;
        providerValue = id;
        return true;
    }

    bool setPlasmaWallpaper(const QString& imagePath) override {
        ++plasmaWrites;
        lastPlasmaWallpaper = imagePath;
        return true;
    }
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

    void screenMoveTargetsTheRequestedWindowOutput() {
        using caelestia::services::canSendWindowToOutput;
        using caelestia::services::kSendToOutputMinVersion;

        QCOMPARE(kSendToOutputMinVersion, quint32{ 15 });
        // The requested window and a resolved wl_output, on a protocol that
        // has send_to_output.
        QVERIFY(canSendWindowToOutput(true, true, 15));
        QVERIFY(canSendWindowToOutput(true, true, 20));
    }

    void screenMoveIgnoresMissingWindowOrOutput() {
        using caelestia::services::canSendWindowToOutput;

        // Unknown window address.
        QVERIFY(!canSendWindowToOutput(false, true, 20));
        // Unknown screen name, or a screen with no wl_output.
        QVERIFY(!canSendWindowToOutput(true, false, 20));
        QVERIFY(!canSendWindowToOutput(false, false, 20));
        // Protocol older than send_to_output.
        QVERIFY(!canSendWindowToOutput(true, true, 14));
        QVERIFY(!canSendWindowToOutput(true, true, 0));
    }

    void allDesktopsFollowsAnEmptyDesktopList() {
        using caelestia::services::windowIsOnAllDesktops;

        // Initial state received, workspaces published, no desktop assigned:
        // Plasma's representation of a window pinned to all desktops.
        QVERIFY(windowIsOnAllDesktops(true, true, true, true));
    }

    void allDesktopsIsNotInferredFromEveryCurrentDesktop() {
        using caelestia::services::windowIsOnAllDesktops;

        // Assigned to desktops 1 and 2 while those are the only desktops.
        // The assignment is explicit, so the window is not on all desktops.
        QVERIFY(!windowIsOnAllDesktops(true, true, true, false));
    }

    void allDesktopsKeepsTheUnknownStateGuards() {
        using caelestia::services::windowIsOnAllDesktops;

        // Before the window's initial state, an empty list is unknown.
        QVERIFY(!windowIsOnAllDesktops(false, true, true, true));
        // Before the workspace state exists.
        QVERIFY(!windowIsOnAllDesktops(true, false, false, true));
        // Before the compositor has published any virtual desktops.
        QVERIFY(!windowIsOnAllDesktops(true, true, false, true));
    }

    void screenMoveHasNoGlobalShortcutFallback() {
        const QDir testsDir(QFileInfo(QString::fromUtf8(__FILE__)).absolutePath());
        QFile bridge(testsDir.filePath(QStringLiteral("../src/Caelestia/Services/kwinactivewindowbridge.cpp")));
        QVERIFY2(bridge.open(QIODevice::ReadOnly), qPrintable(bridge.fileName()));
        const QByteArray source = bridge.readAll();

        QVERIFY(source.contains("send_to_output"));
        QVERIFY(source.contains("QWaylandScreen"));
        QVERIFY(!source.contains("invokeShortcut"));
        QVERIFY(!source.contains("kglobalaccel"));
        QVERIFY(!source.contains("Window One Screen"));
        QVERIFY(!source.contains("hopWindowTowardOutput"));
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
        fake->swipeOffsetValue = 0.125;
        fake->swipeOffsetByOutputMap.insert(QStringLiteral("DP-1"), -0.25);
        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(backend), stateDir.path());
        auto* workspaces = port.workspaces();
        QVERIFY(workspaces);

        QCOMPARE(workspaces->list().size(), 2);
        QCOMPARE(workspaces->activeId(), 1);
        QCOMPARE(workspaces->swipeOffset(), 0.125);
        QCOMPARE(workspaces->swipeOffsetByOutput().value(QStringLiteral("DP-1")).toDouble(), -0.25);
        QCOMPARE(workspaces->activeWorkspaceFor(QStringLiteral("HDMI-1")), 1);
        QCOMPARE(workspaces->activeWorkspaceUuidFor(QStringLiteral("HDMI-1")), QStringLiteral("ws-1"));

        QSignalSpy activeSpy(workspaces, &WorkspacesPort::activeIdChanged);
        QSignalSpy listSpy(workspaces, &WorkspacesPort::listChanged);
        QSignalSpy activeByOutputSpy(workspaces, &WorkspacesPort::activeByOutputChanged);
        QSignalSpy swipeSpy(workspaces, &WorkspacesPort::swipeOffsetChanged);
        QSignalSpy swipeByOutputSpy(workspaces, &WorkspacesPort::swipeOffsetByOutputChanged);
        QSignalSpy showingSpy(workspaces, &WorkspacesPort::showingDesktopChanged);

        workspaces->switchTo(QStringLiteral("ws-2"), QStringLiteral("HDMI-1"));
        QCOMPARE(fake->lastSwitchId, QStringLiteral("ws-2"));
        QCOMPARE(fake->lastSwitchOutput, QStringLiteral("HDMI-1"));
        QCOMPARE(workspaces->activeId(), 2);
        QCOMPARE(workspaces->activeWorkspaceFor(QStringLiteral("HDMI-1")), 2);
        QVERIFY(workspaces->workspaceOnOtherScreen(2, QStringLiteral("DP-1")));
        QVERIFY(!workspaces->workspaceOnOtherScreen(2, QStringLiteral("HDMI-1")));
        QVERIFY(!workspaces->workspaceOnOtherScreen(2, QString()));
        QVERIFY(!workspaces->workspaceOnOtherScreen(0, QStringLiteral("DP-1")));
        QVERIFY(!workspaces->workspaceOnOtherScreen(3, QStringLiteral("DP-1")));
        QCOMPARE(activeSpy.count(), 1);
        QCOMPARE(listSpy.count(), 1);
        QCOMPARE(activeByOutputSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 0);
        QCOMPARE(swipeByOutputSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 0);

        workspaces->createWorkspace(QStringLiteral("Work"));
        QCOMPARE(workspaces->list().size(), 3);
        QCOMPARE(workspaces->indexForId(QStringLiteral("ws-3")), 3);
        QCOMPARE(workspaces->uuidForIndex(3), QStringLiteral("ws-3"));
        QCOMPARE(activeSpy.count(), 1);
        QCOMPARE(listSpy.count(), 2);
        QCOMPARE(activeByOutputSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 0);
        QCOMPARE(swipeByOutputSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 0);

        workspaces->setShowingDesktop(true);
        QVERIFY(workspaces->showingDesktop());
        QCOMPARE(showingSpy.count(), 1);
        QCOMPARE(listSpy.count(), 2);
        QCOMPARE(activeSpy.count(), 1);

        workspaces->nextDesktop();
        QCOMPARE(workspaces->activeId(), 3);
        QCOMPARE(activeSpy.count(), 2);
        QCOMPARE(listSpy.count(), 3);
        QCOMPARE(activeByOutputSpy.count(), 1);

        workspaces->previousDesktop();
        QCOMPARE(workspaces->activeId(), 2);
        QCOMPARE(activeSpy.count(), 3);
        QCOMPARE(listSpy.count(), 4);

        workspaces->removeWorkspace(QStringLiteral("ws-3"));
        QCOMPARE(workspaces->list().size(), 2);
        QCOMPARE(activeSpy.count(), 3);
        QCOMPARE(listSpy.count(), 5);
        QCOMPARE(activeByOutputSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 0);
        QCOMPARE(swipeByOutputSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 1);
    }

    void workspacesPortSignalsStayIsolated() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto backend = std::make_unique<FakeWorkspacesBackend>();
        auto* fake = backend.get();
        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::move(backend), stateDir.path());
        auto* workspaces = port.workspaces();
        QVERIFY(workspaces);

        QSignalSpy listSpy(workspaces, &WorkspacesPort::listChanged);
        QSignalSpy activeSpy(workspaces, &WorkspacesPort::activeIdChanged);
        QSignalSpy activeByOutputSpy(workspaces, &WorkspacesPort::activeByOutputChanged);
        QSignalSpy swipeSpy(workspaces, &WorkspacesPort::swipeOffsetChanged);
        QSignalSpy swipeByOutputSpy(workspaces, &WorkspacesPort::swipeOffsetByOutputChanged);
        QSignalSpy showingSpy(workspaces, &WorkspacesPort::showingDesktopChanged);
        QSignalSpy trackerSpy(workspaces, &WorkspacesPort::trackerChanged);

        fake->updateSwipeOffset(0.25);
        QCOMPARE(workspaces->swipeOffset(), 0.25);
        QCOMPARE(swipeSpy.count(), 1);
        QCOMPARE(listSpy.count(), 0);
        QCOMPARE(activeSpy.count(), 0);
        QCOMPARE(activeByOutputSpy.count(), 0);
        QCOMPARE(swipeByOutputSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 0);
        QCOMPARE(trackerSpy.count(), 0);

        fake->updateSwipeOffsetByOutput({ { QStringLiteral("HDMI-1"), 0.5 } });
        QCOMPARE(workspaces->swipeOffsetByOutput().value(QStringLiteral("HDMI-1")).toDouble(), 0.5);
        QCOMPARE(swipeByOutputSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 1);
        QCOMPARE(listSpy.count(), 0);
        QCOMPARE(activeSpy.count(), 0);
        QCOMPARE(activeByOutputSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 0);
        QCOMPARE(trackerSpy.count(), 0);

        fake->updateActiveByOutput({ { QStringLiteral("HDMI-1"), 2 } });
        QCOMPARE(workspaces->activeByOutput().value(QStringLiteral("HDMI-1")).toInt(), 2);
        QCOMPARE(activeByOutputSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 1);
        QCOMPARE(swipeByOutputSpy.count(), 1);
        QCOMPARE(listSpy.count(), 0);
        QCOMPARE(activeSpy.count(), 0);
        QCOMPARE(showingSpy.count(), 0);

        fake->setShowingDesktop(true);
        QVERIFY(workspaces->showingDesktop());
        QCOMPARE(showingSpy.count(), 1);
        QCOMPARE(swipeSpy.count(), 1);
        QCOMPARE(swipeByOutputSpy.count(), 1);
        QCOMPARE(activeByOutputSpy.count(), 1);
        QCOMPARE(listSpy.count(), 0);
        QCOMPARE(activeSpy.count(), 0);
        QCOMPARE(trackerSpy.count(), 0);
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

    void kwinWorkspacesBackendReportsTrackerDisabledAsOk() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, false);

        FakeTracker fake;
        KwinWorkspacesBackend backend(std::move(fake.ops));
        QSignalSpy trackerSpy(&backend, &WorkspacesBackend::trackerChanged);

        backend.refreshTracker();

        QCOMPARE(backend.trackerStatus(), QStringLiteral("ok"));
        QVERIFY(backend.trackerDetail().isEmpty());
        QCOMPARE(fake.introspects, 0);
        QCOMPARE(trackerSpy.count(), 1);
    }

    void kwinWorkspacesBackendReportsTrackerWithoutBus() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, true);

        FakeTracker fake;
        fake.connected = false;
        KwinWorkspacesBackend backend(std::move(fake.ops));

        backend.refreshTracker();

        QCOMPARE(backend.trackerStatus(), QStringLiteral("unknown"));
        QVERIFY(backend.trackerDetail().isEmpty());
        QCOMPARE(fake.introspects, 0);
    }

    void kwinWorkspacesBackendReportsRegisteredTrackerAsOk() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, true);

        FakeTracker fake;
        fake.registered = true;
        KwinWorkspacesBackend backend(std::move(fake.ops));
        QSignalSpy trackerSpy(&backend, &WorkspacesBackend::trackerChanged);

        backend.refreshTracker();

        QCOMPARE(backend.trackerStatus(), QStringLiteral("ok"));
        QVERIFY(backend.trackerDetail().isEmpty());
        QCOMPARE(fake.introspects, 1);
        QCOMPARE(fake.loads, 0);
        QCOMPARE(trackerSpy.count(), 1);
    }

    void kwinWorkspacesBackendLoadsTrackerOnDemand() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, true);

        FakeTracker fake;
        fake.loadRegisters = true;
        KwinWorkspacesBackend backend(std::move(fake.ops));

        backend.refreshTracker();

        QCOMPARE(fake.introspects, 2);
        QCOMPARE(fake.loads, 1);
        QCOMPARE(backend.trackerStatus(), QStringLiteral("ok"));
        QVERIFY(backend.trackerDetail().isEmpty());
    }

    void kwinWorkspacesBackendReportsTrackerVersionMismatch() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, true);

        FakeTracker fake;
        fake.installedVersion = QStringLiteral("6.3.0");
        fake.runningVersion = QStringLiteral("6.4.1");
        KwinWorkspacesBackend backend(std::move(fake.ops));
        QSignalSpy trackerSpy(&backend, &WorkspacesBackend::trackerChanged);

        backend.refreshTracker();

        QCOMPARE(fake.introspects, 2);
        QCOMPARE(fake.loads, 1);
        QCOMPARE(backend.trackerStatus(), QStringLiteral("missing"));
        QCOMPARE(backend.trackerDetail(), QStringLiteral("built for KWin 6.3.0, KWin 6.4.1 running"));
        QCOMPARE(trackerSpy.count(), 1);
    }

    void kwinWorkspacesBackendReportsMissingTrackerWithoutVersionMismatch() {
        QTemporaryDir configDir;
        QVERIFY(configDir.isValid());
        ScopedEnvironmentVariable configHome("XDG_CONFIG_HOME", configDir.path().toUtf8());
        writeTrackerConfig(configDir, true);

        FakeTracker fake;
        fake.installedVersion = QStringLiteral("6.4.1");
        fake.runningVersion = QStringLiteral("6.4.1");
        KwinWorkspacesBackend backend(std::move(fake.ops));

        backend.refreshTracker();

        QCOMPARE(backend.trackerStatus(), QStringLiteral("missing"));
        QCOMPARE(backend.trackerDetail(), QStringLiteral("not registered by KWin"));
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
        QCOMPARE(windows->filterWindows(QVariant(), QVariant(), QString(), true).size(), 2);
        QCOMPARE(windows->filterWindows(QVariant::fromValue(nullptr), QVariant(), QString(), true).size(), 2);
        QCOMPARE(windows->filterWindows(QVariant(QVariantList{}), QVariant(), QStringLiteral("DP-1"), true).size(), 0);
        // QML marshals an empty JS array as a valid QVariantList with isNull() == true.
        const QVariant nullEmptyList(QMetaType::fromType<QVariantList>(), nullptr);
        QCOMPARE(windows->filterWindows(nullEmptyList, QVariant(), QStringLiteral("DP-1"), true).size(), 0);
        QCOMPARE(windows->filterWindows(QStringLiteral("bad"), QVariant(), QStringLiteral("DP-1"), true).size(), 0);
        QCOMPARE(windows->filterWindows(42, QVariant(), QStringLiteral("DP-1"), true).size(), 0);

        const QVariantMap onAllDesktops = { { QStringLiteral("address"), QStringLiteral("a3") },
            { QStringLiteral("class"), QStringLiteral("org.kde.konsole") },
            { QStringLiteral("output"), QStringLiteral("DP-1") },
            { QStringLiteral("workspace"),
                QVariantMap{ { QStringLiteral("id"), -1 }, { QStringLiteral("uuid"), QString() } } } };
        QVERIFY(!windows->isWindowOnWorkspace(onAllDesktops, 1, false));
        QVERIFY(windows->isWindowOnWorkspace(onAllDesktops, 1, true));
        QCOMPARE(
            windows->filterWindows(QVariantList{ first, onAllDesktops }, 1, QStringLiteral("DP-1"), false).size(), 1);
        QCOMPARE(
            windows->filterWindows(QVariantList{ first, onAllDesktops }, 1, QStringLiteral("DP-1"), true).size(), 2);
        QCOMPARE(windows->openedApp(QStringLiteral("DP-1")).toMap().value(QStringLiteral("address")).toString(),
            QStringLiteral("a1"));

        QVERIFY(windows->classNamesApp(QStringLiteral("firefox"), QStringList{ QStringLiteral("firefox.desktop") }));
        QVERIFY(!windows->classNamesApp(QStringLiteral("steam_app_1"), QStringList{ QStringLiteral("steam_app_2") }));
        QVERIFY(windows->windowMatchesApp(first, QStringList{ QStringLiteral("firefox") }));
        // A name may only be part of another at a separator, or unityhub would claim unity.
        QVERIFY(!windows->classNamesApp(QStringLiteral("unity"), QStringList{ QStringLiteral("unityhub") }));
        QVERIFY(!windows->classNamesApp(QStringLiteral("unityhub"), QStringList{ QStringLiteral("unity") }));
        QVERIFY(
            windows->classNamesApp(QStringLiteral("org.gnome.nautilus"), QStringList{ QStringLiteral("nautilus") }));
        // Steam's per-game and proton classes only ever match themselves.
        QVERIFY(!windows->classNamesApp(QStringLiteral("steam_proton"), QStringList{ QStringLiteral("steam") }));
        QVERIFY(!windows->classNamesApp(QStringLiteral("steam"), QStringList{ QStringLiteral("steam_proton") }));
        QVERIFY(windows->classNamesApp(QStringLiteral("steam_proton"), QStringList{ QStringLiteral("steam_proton") }));

        // QML hands a JS array over as a QJSValue, not as a list.
        QJSEngine engine;
        const auto jsNames = QVariant::fromValue(engine.evaluate(QStringLiteral("['other', 'firefox.desktop']")));
        QCOMPARE(jsNames.metaType(), QMetaType::fromType<QJSValue>());
        QVERIFY(windows->classNamesApp(QStringLiteral("firefox"), jsNames));
        QVERIFY(windows->windowMatchesApp(first, jsNames));
        QVERIFY(!windows->classNamesApp(QStringLiteral("krita"), jsNames));
        QVERIFY(!windows->classNamesApp(
            QStringLiteral("firefox"), QVariant::fromValue(engine.evaluate(QStringLiteral("[]")))));
        QVERIFY(!windows->classNamesApp(
            QStringLiteral("firefox"), QVariant::fromValue(engine.evaluate(QStringLiteral("() => 'firefox'")))));
        QVERIFY(!windows->isIgnoredWindow(QVariantMap{ { QStringLiteral("class"), QStringLiteral("foo") },
                                              { QStringLiteral("tags"), QStringLiteral("") } },
            QVariant::fromValue(engine.evaluate(QStringLiteral("[null, undefined, {}]")))));
        QVERIFY(windows->isXwaylandVideoBridge(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("org.kde.xwaylandvideobridge") } }));
        QVERIFY(windows->isIgnoredWindow(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("org.kde.xwaylandvideobridge") } }, QVariant()));
        QVERIFY(windows->isIgnoredWindow(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("quickshell") } }, QVariant()));
        QVERIFY(windows->isIgnoredWindow(QVariantMap{ { QStringLiteral("class"), QStringLiteral("foo") },
                                             { QStringLiteral("tags"), QStringLiteral("hide_in_bar*") } },
            QStringList{ QStringLiteral("hide_in_bar") }));
        QVERIFY(windows->isIgnoredWindow(
            QVariantMap{ { QStringLiteral("class"), QStringLiteral("foo") },
                { QStringLiteral("tags"), QStringList{ QStringLiteral("fallback") } },
                { QStringLiteral("lastIpcObject"), QVariantMap{ { QStringLiteral("tags"), QVariant() } } } },
            QStringList{ QStringLiteral("fallback") }));

        windows->focusWindow(QStringLiteral("a1"));
        windows->closeWindow(QStringLiteral("a2"));
        windows->minimizeWindow(QStringLiteral("a1"));
        windows->maximizeWindow(QStringLiteral("a1"), true, false);
        windows->raiseWindow(QStringLiteral("a2"));
        windows->setWindowProperty(QStringLiteral("a2"), QStringLiteral("skipTaskbar"), true);
        windows->setWindowDesktop(QStringLiteral("a1"), 2);
        windows->sendToOutput(QStringLiteral("a2"), QStringLiteral("DP-1"));
        windows->setFullscreen(QStringLiteral("a1"), true);
        windows->setMaximized(QStringLiteral("a2"), true);
        windows->requestMove(QStringLiteral("a1"));
        windows->requestResize(QStringLiteral("a2"));
        windows->highlightWindow(QStringLiteral("a1"));
        windows->clearHighlight();
        windows->showAppMenu(QStringLiteral("svc"), QStringLiteral("/Menu"), 10, 20, 3);
        windows->refreshWindows();

        QCOMPARE(fake->lastFocus, QStringLiteral("a1"));
        QCOMPARE(fake->lastClose, QStringLiteral("a2"));
        QCOMPARE(fake->lastMinimize, QStringLiteral("a1"));
        QCOMPARE(fake->lastRaise, QStringLiteral("a2"));
        QCOMPARE(fake->lastPropertyAddress, QStringLiteral("a2"));
        QCOMPARE(fake->lastProperty, QStringLiteral("skipTaskbar"));
        QCOMPARE(fake->lastPropertyEnable, true);
        QCOMPARE(fake->lastDesktopAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastDesktopId, 2);
        QCOMPARE(fake->lastOutputAddress, QStringLiteral("a2"));
        QCOMPARE(fake->lastOutputName, QStringLiteral("DP-1"));
        QCOMPARE(fake->lastFullscreenAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastFullscreen, true);
        QCOMPARE(fake->lastMaximized, true);
        QCOMPARE(fake->lastMoveAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastResizeAddress, QStringLiteral("a2"));
        QCOMPARE(fake->lastHighlight, QStringLiteral("a1"));
        QCOMPARE(fake->clearHighlightCalls, 1);
        QCOMPARE(fake->lastMenuService, QStringLiteral("svc"));
        QCOMPARE(fake->lastMenuObject, QStringLiteral("/Menu"));
        QCOMPARE(fake->lastMenuX, 10);
        QCOMPARE(fake->lastMenuY, 20);
        QCOMPARE(fake->lastMenuAction, 3);
        QCOMPARE(fake->refreshCalls, 1);

        QObject geometryAnchor;
        windows->setMinimizeGeometry(&geometryAnchor, QStringLiteral("a1"), 12, 34, 56, 78);
        QCOMPARE(fake->setMinimizeGeometryCalls, 1);
        QVERIFY(fake->lastGeometryAnchor == &geometryAnchor);
        QCOMPARE(fake->lastGeometryAddress, QStringLiteral("a1"));
        QCOMPARE(fake->lastGeometryX, 12);
        QCOMPARE(fake->lastGeometryY, 34);
        QCOMPARE(fake->lastGeometryWidth, 56);
        QCOMPARE(fake->lastGeometryHeight, 78);

        windows->clearMinimizeGeometry(&geometryAnchor, QStringLiteral("a1"));
        QCOMPARE(fake->clearMinimizeGeometryCalls, 1);
        QVERIFY(fake->lastClearGeometryAnchor == &geometryAnchor);
        QCOMPARE(fake->lastClearGeometryAddress, QStringLiteral("a1"));

        workspaces->createWorkspace(QStringLiteral("3"));
        QCOMPARE(fake->refreshCalls, 2);
    }

    void minimizeGeometrySurfaceRejectsNonItemAnchors() {
        QObject anchor;
        QVERIFY(caelestia::services::MinimizeGeometrySurface::windowFor(nullptr) == nullptr);
        QVERIFY(caelestia::services::MinimizeGeometrySurface::windowFor(&anchor) == nullptr);
        QVERIFY(caelestia::services::MinimizeGeometrySurface::surfaceKey(nullptr) == 0);

        caelestia::services::MinimizeGeometrySurface surface;
        QVERIFY(!surface.set(nullptr, QStringLiteral("a1"), 0, 0, 10, 10));
        QVERIFY(!surface.clear(nullptr, QStringLiteral("a1")));
    }

    void keyboardPortExposesLockStateAndLayouts() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto keyboardBackend = std::make_unique<FakeKeyboardBackend>();
        auto* fake = keyboardBackend.get();
        fake->layoutList = {
            QVariantMap{ { QStringLiteral("name"), QStringLiteral("us") },
                { QStringLiteral("label"), QStringLiteral("English (US)") },
                { QStringLiteral("token"), QStringLiteral("us") } },
            QVariantMap{ { QStringLiteral("name"), QStringLiteral("de") },
                { QStringLiteral("label"), QStringLiteral("German") },
                { QStringLiteral("token"), QStringLiteral("de") } },
        };
        fake->activeIndexValue = 0;
        fake->capsValue = true;

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::make_unique<FakeWorkspacesBackend>(),
            std::make_unique<FakeMonitorsBackend>(), std::make_unique<FakeWindowsBackend>(),
            std::make_unique<FakeShortcutsBackend>(), std::move(keyboardBackend), stateDir.path());
        auto* keyboard = port.keyboard();
        QVERIFY(keyboard);

        QCOMPARE(keyboard->layouts().size(), 2);
        QCOMPARE(keyboard->activeIndex(), 0);
        QCOMPARE(keyboard->activeLabel(), QStringLiteral("English (US)"));
        QCOMPARE(keyboard->activeShortLabel(), QStringLiteral("us"));
        QVERIFY(keyboard->capsLock());
        QVERIFY(!keyboard->numLock());
        QVERIFY(!keyboard->started());

        QSignalSpy startedSpy(keyboard, &KeyboardPort::startedChanged);
        QSignalSpy layoutsSpy(keyboard, &KeyboardPort::layoutsChanged);
        QSignalSpy activeSpy(keyboard, &KeyboardPort::activeIndexChanged);
        QSignalSpy activeLayoutSpy(keyboard, &KeyboardPort::activeLayoutChanged);
        QSignalSpy capsSpy(keyboard, &KeyboardPort::capsLockChanged);
        QSignalSpy numSpy(keyboard, &KeyboardPort::numLockChanged);

        keyboard->start();
        QCOMPARE(fake->startCalls, 1);
        QVERIFY(keyboard->started());
        QCOMPARE(startedSpy.count(), 1);

        keyboard->refresh();
        QCOMPARE(fake->refreshCalls, 1);

        fake->setLayouts(
            {
                QVariantMap{ { QStringLiteral("name"), QStringLiteral("fr") },
                    { QStringLiteral("label"), QStringLiteral("French") },
                    { QStringLiteral("token"), QStringLiteral("fr") } },
            },
            0);
        QCOMPARE(layoutsSpy.count(), 1);
        QCOMPARE(activeSpy.count(), 0);
        QCOMPARE(activeLayoutSpy.count(), 1);
        QCOMPARE(keyboard->activeLabel(), QStringLiteral("French"));
        QCOMPARE(keyboard->activeShortLabel(), QStringLiteral("fr"));

        keyboard->switchTo(0);
        QCOMPARE(fake->switchCalls, 1);
        QCOMPARE(fake->lastSwitch, 0);

        fake->setCaps(false);
        fake->setNum(true);
        QCOMPARE(capsSpy.count(), 1);
        QCOMPARE(numSpy.count(), 1);
        QCOMPARE(keyboard->shortLabel(QStringLiteral("Deutschland"), QStringLiteral("de-DE")), QStringLiteral("deu"));
        QCOMPARE(keyboard->shortLabel(QStringLiteral("English (US)"), QStringLiteral("us")), QStringLiteral("us"));
    }

    void shortcutsPortExposesBindingsAndRegistrations() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto shortcutsBackend = std::make_unique<FakeShortcutsBackend>();
        auto* fake = shortcutsBackend.get();
        fake->keybindsValue = { QVariantMap{ { QStringLiteral("name"), QStringLiteral("launcher") },
            { QStringLiteral("bind"), QStringLiteral("Meta+Space") } } };
        fake->queryValue = fake->keybindsValue;
        fake->getKeyValue = QStringLiteral("Meta+Space");
        fake->collisionValue = QStringLiteral("KWin - Existing");
        fake->partCollisionValue = QStringLiteral("Existing");
        fake->initializedValue = true;

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::make_unique<FakeWorkspacesBackend>(),
            std::make_unique<FakeMonitorsBackend>(), std::make_unique<FakeWindowsBackend>(),
            std::move(shortcutsBackend), std::make_unique<FakeKeyboardBackend>(), stateDir.path());
        auto* shortcuts = port.shortcuts();
        QVERIFY(shortcuts);

        QCOMPARE(shortcuts->keybinds().size(), 1);
        QVERIFY(shortcuts->initialized());
        QCOMPARE(shortcuts->getKey(QStringLiteral("launcher")), QStringLiteral("Meta+Space"));
        QCOMPARE(shortcuts->query(QString(), true).size(), 1);
        QCOMPARE(shortcuts->getKeyCollision(QStringLiteral("launcher")), QStringLiteral("KWin - Existing"));
        QCOMPARE(shortcuts->getKeyCollisionForPart(QStringLiteral("launcher"), QStringLiteral("Meta")),
            QStringLiteral("Existing"));
        QCOMPARE(shortcuts->collisionForKey(QStringLiteral("Meta+Space")), QStringLiteral("KWin - Existing"));

        QSignalSpy keybindsSpy(shortcuts, &ShortcutsPort::keybindsChanged);
        QSignalSpy initializedSpy(shortcuts, &ShortcutsPort::initializedChanged);
        QSignalSpy loadedSpy(shortcuts, &ShortcutsPort::loaded);
        QSignalSpy activatedSpy(shortcuts, &ShortcutsPort::shortcutActivated);
        QSignalSpy blockedSpy(shortcuts, &ShortcutsPort::globalShortcutsBlockedChanged);

        shortcuts->load();
        QCOMPARE(fake->loadCalls, 1);
        fake->fireLoaded();
        fake->fireKeybindsChanged();
        fake->fireInitializedChanged();
        QCOMPARE(loadedSpy.count(), 1);
        QCOMPARE(keybindsSpy.count(), 1);
        QCOMPARE(initializedSpy.count(), 1);

        shortcuts->setKey(QStringLiteral("launcher"), QStringLiteral("Meta+K"));
        QCOMPARE(fake->lastSetName, QStringLiteral("launcher"));
        QCOMPARE(fake->lastSetKey, QStringLiteral("Meta+K"));
        shortcuts->resetKey(QStringLiteral("launcher"));
        QCOMPARE(fake->resetCalls, 1);

        const int id = shortcuts->registerShortcut(
            QStringLiteral("demo"), QStringLiteral("Demo shortcut"), QStringLiteral("Meta+D"));
        QCOMPARE(fake->registerCalls, 1);
        QVERIFY(fake->registered.contains(id));
        QCOMPARE(fake->registered.value(id).value(QStringLiteral("key")).toString(), QStringLiteral("Meta+D"));
        shortcuts->updateShortcut(id, QStringLiteral("demo2"), QStringLiteral("Demo 2"), QStringLiteral("Meta+E"));
        QCOMPARE(fake->updateCalls, 1);
        QCOMPARE(fake->registered.value(id).value(QStringLiteral("name")).toString(), QStringLiteral("demo2"));
        fake->fireActivated(id);
        QCOMPARE(activatedSpy.count(), 1);
        QCOMPARE(activatedSpy.takeFirst().at(0).toInt(), id);
        shortcuts->unregisterShortcut(id);
        QCOMPARE(fake->unregisterCalls, 1);
        QVERIFY(!fake->registered.contains(id));

        shortcuts->activate(QStringLiteral("KrohnkiteFocusUp"));
        QCOMPARE(fake->activateCalls, 1);
        QCOMPARE(fake->lastAction, QStringLiteral("KrohnkiteFocusUp"));

        shortcuts->blockGlobalShortcuts(true);
        QVERIFY(fake->blockCalls);
        QVERIFY(fake->lastBlocked);
        QCOMPARE(blockedSpy.count(), 1);
        QCOMPARE(blockedSpy.takeFirst().at(0).toBool(), true);
    }

    void compositorPortExposesCapabilitiesEffectsAndSettings() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto compositorBackend = std::make_unique<FakeCompositorBackend>();
        auto* fake = compositorBackend.get();
        fake->betterBlurValue = true;
        auto settingsBackend = std::make_unique<FakeDesktopSettingsBackend>();

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::make_unique<FakeWorkspacesBackend>(),
            std::make_unique<FakeMonitorsBackend>(), std::make_unique<FakeWindowsBackend>(),
            std::make_unique<FakeShortcutsBackend>(), std::make_unique<FakeKeyboardBackend>(),
            std::move(compositorBackend), std::move(settingsBackend), stateDir.path());
        auto* compositor = port.compositor();
        QVERIFY(compositor);

        QCOMPARE(compositor->desktopName(), QStringLiteral("KDE"));
        QVERIFY(compositor->isKde());
        QVERIFY(compositor->betterBlurDxEnabled());

        QSignalSpy effectsSpy(compositor, &CompositorPort::loadedEffectsChanged);
        QSignalSpy settingsSpy(compositor, &CompositorPort::settingsChanged);
        QSignalSpy scriptSpy(compositor, &CompositorPort::scriptFinished);

        fake->refreshedEffects = { QStringLiteral("zoom"), QStringLiteral("invert") };
        compositor->refreshEffects();
        QCOMPARE(fake->refreshCalls, 1);
        QCOMPARE(compositor->loadedEffects().size(), 2);
        QCOMPARE(compositor->loadedEffects().at(0).toString(), QStringLiteral("zoom"));
        QCOMPARE(effectsSpy.count(), 1);

        compositor->setEffectLoaded(QStringLiteral("zoom"), true);
        QCOMPARE(fake->setEffectCalls, 1);
        QCOMPARE(fake->lastEffectName, QStringLiteral("zoom"));
        QVERIFY(fake->lastEffectLoaded);

        compositor->reconfigure();
        QCOMPARE(fake->reconfigureCalls, 1);

        compositor->setMagicLampEnabled(true);
        QCOMPARE(fake->magicLampCalls, 1);
        QVERIFY(fake->lastMagicLamp);
        compositor->setTabBoxHighlightWindows(true);
        compositor->setTabBoxCurrentDesktopOnly(true);
        compositor->setTabBoxAllScreens(true);
        compositor->setTabBoxShowMinimized(true);
        QCOMPARE(fake->highlightCalls, 1);
        QVERIFY(fake->lastHighlight);
        QCOMPARE(fake->desktopOnlyCalls, 1);
        QVERIFY(fake->lastDesktopOnly);
        QCOMPARE(fake->allScreensCalls, 1);
        QVERIFY(fake->lastAllScreens);
        QCOMPARE(fake->showMinimizedCalls, 1);
        QVERIFY(fake->lastShowMinimized);
        QCOMPARE(settingsSpy.count(), 5);

        QVERIFY(compositor->runScript(QStringLiteral("/tmp/window-placement.js"), QStringLiteral("script body")));
        QCOMPARE(fake->runScriptCalls, 1);
        QCOMPARE(fake->lastScriptPath, QStringLiteral("/tmp/window-placement.js"));
        QCOMPARE(fake->lastScriptBody, QStringLiteral("script body"));
        fake->fireScriptFinished(true);
        QCOMPARE(scriptSpy.count(), 1);
        QCOMPARE(scriptSpy.takeFirst().at(0).toBool(), true);
    }

    void settingsPortReadsAndWritesDesktopChoices() {
        QTemporaryDir stateDir;
        QVERIFY(stateDir.isValid());

        auto settingsBackend = std::make_unique<FakeDesktopSettingsBackend>();
        auto* fake = settingsBackend.get();
        fake->displayValue = QStringLiteral("primary");
        fake->wallpaperValue = QStringLiteral("/tmp/lock.png");
        fake->providerValue = QStringLiteral("google");

        DesktopPort port(std::make_unique<FakeEffectsBackend>(), std::make_unique<FakeWorkspacesBackend>(),
            std::make_unique<FakeMonitorsBackend>(), std::make_unique<FakeWindowsBackend>(),
            std::make_unique<FakeShortcutsBackend>(), std::make_unique<FakeKeyboardBackend>(),
            std::make_unique<FakeCompositorBackend>(), std::move(settingsBackend), stateDir.path());
        auto* settings = port.settings();
        QVERIFY(settings);

        QCOMPARE(settings->lockScreenDisplay(), QStringLiteral("primary"));
        QCOMPARE(settings->lockScreenWallpaper(), QStringLiteral("/tmp/lock.png"));
        QCOMPARE(settings->webSearchProvider(), QStringLiteral("google"));

        QSignalSpy displaySpy(settings, &DesktopSettingsPort::lockScreenDisplayChanged);
        QSignalSpy wallpaperSpy(settings, &DesktopSettingsPort::lockScreenWallpaperChanged);
        QSignalSpy providerSpy(settings, &DesktopSettingsPort::webSearchProviderChanged);

        QVERIFY(settings->setLockScreenDisplay(QStringLiteral("DP-1")));
        QCOMPARE(fake->displayWrites, 1);
        QCOMPARE(settings->lockScreenDisplay(), QStringLiteral("DP-1"));
        QCOMPARE(displaySpy.count(), 1);

        QVERIFY(settings->setLockScreenWallpaper(QStringLiteral("/tmp/new.png")));
        QCOMPARE(fake->wallpaperWrites, 1);
        QCOMPARE(settings->lockScreenWallpaper(), QStringLiteral("/tmp/new.png"));
        QCOMPARE(wallpaperSpy.count(), 1);

        QVERIFY(settings->setWebSearchProvider(QStringLiteral("duckduckgo")));
        QCOMPARE(fake->providerWrites, 1);
        QCOMPARE(settings->webSearchProvider(), QStringLiteral("duckduckgo"));
        QCOMPARE(providerSpy.count(), 1);

        QVERIFY(settings->setFaceAuthEnabled(true));
        QCOMPARE(fake->faceAuthWrites, 1);
        QVERIFY(fake->faceAuthValue);

        QVERIFY(settings->setPlasmaWallpaper(QStringLiteral("/tmp/desktop.png")));
        QCOMPARE(fake->plasmaWrites, 1);
        QCOMPARE(fake->lastPlasmaWallpaper, QStringLiteral("/tmp/desktop.png"));
    }
};

} // namespace caelestia::port

QTEST_MAIN(caelestia::port::PortTest)
#include "port-test.moc"
