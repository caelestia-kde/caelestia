#include <QTemporaryDir>
#include <QtTest>
#include <memory>

#include "desktopport.hpp"
#include "effectsbackend.hpp"

namespace caelestia::port {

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
        qputenv("XDG_CONFIG_HOME", configDir.path().toUtf8());
        qputenv("XDG_STATE_HOME", stateDir.path().toUtf8());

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
};

} // namespace caelestia::port

QTEST_MAIN(caelestia::port::PortTest)
#include "port-test.moc"
