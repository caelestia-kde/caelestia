#pragma once

#include <qdbusabstractadaptor.h>
#include <qobject.h>
#include <qqmlintegration.h>

class QTimer;

namespace caelestia::services {

class KscreenOsdBridge;

/// Exports KScreen's OSD interface on this connection so a display-switch request
/// can be forwarded to the shell instead of KScreen's own OSD.
class KscreenOsdAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.kscreen.osdService")

public:
    explicit KscreenOsdAdaptor(KscreenOsdBridge* parent);

public slots:
    void showActionSelector();
    void hideOsd();

private:
    KscreenOsdBridge* m_bridge;
};

/// Claims org.kde.kscreen.osdService and reports each OSD request as a signal,
/// letting the shell open or close its own display menu instead.
class KscreenOsdBridge : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit KscreenOsdBridge(QObject* parent = nullptr);
    ~KscreenOsdBridge() override;

signals:
    void actionSelectorRequested();
    void hideRequested();

private:
    friend class KscreenOsdAdaptor;

    void claimService();

    bool m_serviceRegistered = false;
    QTimer* m_retryTimer = nullptr;
};

} // namespace caelestia::services
