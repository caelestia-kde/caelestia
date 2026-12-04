#include <QtCore>
#include <QtTest>

#include "brightnesswatcher.hpp"

namespace caelestia::services {

class BrightnessWatcherTest : public QObject {
    Q_OBJECT

private slots:

    void classifiesDbusSources() {
        QCOMPARE(BrightnessOsdPolicy::classifyDbusSource(QString(), QString()), DbusBrightnessSource::Unattributed);
        QCOMPARE(
            BrightnessOsdPolicy::classifyDbusSource(QStringLiteral("(internal)"), QStringLiteral("brightness_key")),
            DbusBrightnessSource::InternalInteractive);
        QCOMPARE(BrightnessOsdPolicy::classifyDbusSource(QStringLiteral("(internal)"), QStringLiteral("profile")),
            DbusBrightnessSource::InternalAutomatic);
        QCOMPARE(BrightnessOsdPolicy::classifyDbusSource(QStringLiteral("(internal)"), QString()),
            DbusBrightnessSource::InternalAutomatic);
        QCOMPARE(BrightnessOsdPolicy::classifyDbusSource(QStringLiteral(":1.42"), QString()),
            DbusBrightnessSource::ExternalClient);
    }

    void suppressesAutoBrightnessTicks() {
        BrightnessOsdPolicy policy;
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 6442, true, 1000));
        QCOMPARE(policy.onDbusBrightness(6442, QString(), QString(), 1010), QString());
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 6510, true, 2000));
    }

    void showsOsdWhenAutoBrightnessIsDisabled() {
        BrightnessOsdPolicy policy;
        QVERIFY(policy.onWaylandBrightness(QStringLiteral("eDP-1"), 7000, false, 1000));
    }

    void showsOsdForBrightnessKeyDbusBeforeWayland() {
        BrightnessOsdPolicy policy;
        QCOMPARE(policy.onDbusBrightness(7500, QStringLiteral("(internal)"), QStringLiteral("brightness_key"), 1000),
            QString());
        QVERIFY(policy.onWaylandBrightness(QStringLiteral("eDP-1"), 7500, true, 1020));
        // After correlation window expires, subsequent auto-brightness ticks stay silent.
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 7420, true, 1500));
    }

    void promotesBrightnessKeyWaylandBeforeDbus() {
        BrightnessOsdPolicy policy;
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 7500, true, 1000));
        QCOMPARE(policy.onDbusBrightness(7500, QStringLiteral("(internal)"), QStringLiteral("brightness_key"), 1015),
            QStringLiteral("eDP-1"));
        // Consumed once; a second duplicate does not re-promote the same Wayland tick.
        QCOMPARE(policy.onDbusBrightness(7500, QStringLiteral("(internal)"), QStringLiteral("brightness_key"), 1020),
            QString());
    }

    void doesNotPromoteMismatchedOrStaleSilentAutoTick() {
        BrightnessOsdPolicy policy;
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 6100, true, 1000));
        // Different brightness value (e.g. another monitor adjusted to 8000) must not promote eDP-1.
        QCOMPARE(policy.onDbusBrightness(8000, QStringLiteral(":1.42"), QString(), 1050), QString());

        // Stale tick beyond reverse correlation window must not promote either.
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 6200, true, 2000));
        QCOMPARE(policy.onDbusBrightness(6200, QStringLiteral("(internal)"), QStringLiteral("brightness_key"), 2400),
            QString());
    }

    void suppressesPowerDevilAutomaticProfileChanges() {
        BrightnessOsdPolicy policy;
        QCOMPARE(
            policy.onDbusBrightness(5000, QStringLiteral("(internal)"), QStringLiteral("profile"), 1000), QString());
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 5000, false, 1050));
        // Once the silent window expires, manual changes when auto-brightness is off still show OSD.
        QVERIFY(policy.onWaylandBrightness(QStringLiteral("eDP-1"), 6000, false, 1600));
    }

    void outputRemovalClearsPendingPromotion() {
        BrightnessOsdPolicy policy;
        QVERIFY(!policy.onWaylandBrightness(QStringLiteral("eDP-1"), 7000, true, 1000));
        policy.onOutputRemoved(QStringLiteral("eDP-1"));
        QCOMPARE(policy.onDbusBrightness(7000, QStringLiteral("(internal)"), QStringLiteral("brightness_key"), 1010),
            QString());
    }
};

} // namespace caelestia::services

QTEST_GUILESS_MAIN(caelestia::services::BrightnessWatcherTest)
#include "brightnesswatcher-test.moc"
