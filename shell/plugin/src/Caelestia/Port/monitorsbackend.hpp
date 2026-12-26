#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

class QScreen;

namespace caelestia::services {

class KWinActiveWindowBridge;

}

namespace caelestia::port {

/// The monitor-facing half of the desktop port. QML reads monitor metadata and
/// output state through this interface without naming a compositor or QScreen.
class MonitorsBackend : public QObject {
    Q_OBJECT

public:
    explicit MonitorsBackend(QObject* parent = nullptr)
        : QObject(parent) {}

    ~MonitorsBackend() override = default;

    virtual QVariantList monitors() = 0;
    virtual QString activeOutputName() = 0;
    virtual void setActiveOutputName(const QString& outputName) = 0;
    virtual QString cursorOutputName() = 0;
    virtual QString focusedOutputName() = 0;
    virtual QStringList fullscreenOutputs() = 0;

signals:
    void monitorsChanged();
    void activeOutputNameChanged();
    void fullscreenOutputsChanged();

protected:
    void notifyMonitorsChanged() { Q_EMIT monitorsChanged(); }

    void notifyActiveOutputNameChanged() { Q_EMIT activeOutputNameChanged(); }

    void notifyFullscreenOutputsChanged() { Q_EMIT fullscreenOutputsChanged(); }
};

/// The KDE adapter, backed by the compositor's window bridge and QGuiApplication screens.
class KwinMonitorsBackend final : public MonitorsBackend {
public:
    explicit KwinMonitorsBackend(QObject* parent = nullptr);
    ~KwinMonitorsBackend() override;

    QVariantList monitors() override;
    QString activeOutputName() override;
    void setActiveOutputName(const QString& outputName) override;
    QString cursorOutputName() override;
    QString focusedOutputName() override;
    QStringList fullscreenOutputs() override;

private:
    caelestia::services::KWinActiveWindowBridge* bridge();
    void refreshCursorOutputName();
    void watchScreen(QScreen* screen);
    bool hasScreen(const QString& name) const;

    caelestia::services::KWinActiveWindowBridge* m_bridge = nullptr;
    QString m_cursorOutputName;
};

} // namespace caelestia::port
