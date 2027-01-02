#include "sensorslib.hpp"

#include <qloggingcategory.h>

#include <sensors/sensors.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <vector>

Q_LOGGING_CATEGORY(lcSensorsLib, "caelestia.services.sensorslib", QtInfoMsg)

namespace caelestia::services::sensorslib {

namespace {

std::atomic<bool> g_initOk{ false };
std::once_flag g_initFlag;

void doInit() {
    if (sensors_init(nullptr) != 0) {
        qCWarning(lcSensorsLib, "sensors_init failed");
        g_initOk.store(false, std::memory_order_release);
        return;
    }
    g_initOk.store(true, std::memory_order_release);
    std::atexit([] {
        if (g_initOk.load(std::memory_order_acquire)) {
            sensors_cleanup();
        }
    });
}

[[nodiscard]] std::optional<double> readTempInput(const sensors_chip_name* chip, const sensors_feature* feat) {
    const sensors_subfeature* sf = sensors_get_subfeature(chip, feat, SENSORS_SUBFEATURE_TEMP_INPUT);
    if (!sf) {
        return std::nullopt;
    }
    double value = 0.0;
    if (sensors_get_value(chip, sf->number, &value) != 0) {
        return std::nullopt;
    }
    return value;
}

[[nodiscard]] QByteArray featureLabel(const sensors_chip_name* chip, const sensors_feature* feat) {
    char* raw = sensors_get_label(chip, feat);
    if (!raw) {
        return {};
    }
    QByteArray out(raw);
    std::free(raw);
    return out;
}

bool labelEquals(const QByteArray& label, const char* literal) {
    return label == QByteArrayView(literal);
}

bool labelStartsWith(const QByteArray& label, const char* prefix) {
    const auto n = std::strlen(prefix);
    return static_cast<size_t>(label.size()) >= n && std::memcmp(label.constData(), prefix, n) == 0;
}

struct TempSensor {
    const sensors_chip_name* chip = nullptr;
    const sensors_feature* feat = nullptr;
};

constexpr std::chrono::seconds kSensorRescanInterval{ 30 };

std::mutex g_cacheMutex;
bool g_cpuScanned = false;
bool g_gpuScanned = false;
std::chrono::steady_clock::time_point g_cpuScannedAt{};
std::chrono::steady_clock::time_point g_gpuScannedAt{};
std::vector<TempSensor> g_cpuPrimary;
std::vector<TempSensor> g_cpuFallback;
std::vector<TempSensor> g_gpuPrimary;
std::vector<TempSensor> g_gpuFallback;

[[nodiscard]] bool dueForRescan(bool scanned, std::chrono::steady_clock::time_point scannedAt) {
    if (!scanned)
        return true;
    return std::chrono::steady_clock::now() - scannedAt >= kSensorRescanInterval;
}

void cacheCpuSensors() {
    g_cpuPrimary.clear();
    g_cpuFallback.clear();

    int chipNr = 0;
    while (const sensors_chip_name* chip = sensors_get_detected_chips(nullptr, &chipNr)) {
        int featNr = 0;
        while (const sensors_feature* feat = sensors_get_features(chip, &featNr)) {
            if (feat->type != SENSORS_FEATURE_TEMP) {
                continue;
            }
            const QByteArray label = featureLabel(chip, feat);
            if (label.isEmpty()) {
                continue;
            }

            if (labelStartsWith(label, "Package id ") || labelEquals(label, "Tdie")) {
                g_cpuPrimary.push_back({ .chip = chip, .feat = feat });
            } else if (labelEquals(label, "Tctl")) {
                g_cpuFallback.push_back({ .chip = chip, .feat = feat });
            }
        }
    }

    g_cpuScanned = true;
    g_cpuScannedAt = std::chrono::steady_clock::now();
}

void cacheGpuSensors() {
    g_gpuPrimary.clear();
    g_gpuFallback.clear();

    int chipNr = 0;
    while (const sensors_chip_name* chip = sensors_get_detected_chips(nullptr, &chipNr)) {
        if (chip->bus.type != SENSORS_BUS_TYPE_PCI) {
            continue;
        }

        int featNr = 0;
        while (const sensors_feature* feat = sensors_get_features(chip, &featNr)) {
            if (feat->type != SENSORS_FEATURE_TEMP) {
                continue;
            }
            const QByteArray label = featureLabel(chip, feat);
            if (label.isEmpty()) {
                continue;
            }

            const bool tempIndexed = labelStartsWith(label, "temp") && label.size() > 4 &&
                                     std::isdigit(static_cast<unsigned char>(label[4]));
            const bool isPrimary = tempIndexed || labelEquals(label, "GPU core") || labelEquals(label, "edge");
            const bool isFallback = labelEquals(label, "junction") || labelEquals(label, "mem");

            if (isPrimary) {
                g_gpuPrimary.push_back({ .chip = chip, .feat = feat });
            } else if (isFallback) {
                g_gpuFallback.push_back({ .chip = chip, .feat = feat });
            }
        }
    }

    g_gpuScanned = true;
    g_gpuScannedAt = std::chrono::steady_clock::now();
}

[[nodiscard]] std::optional<double> lastTemp(const std::vector<TempSensor>& sensors) {
    std::optional<double> value;
    for (const TempSensor& sensor : sensors) {
        if (const auto v = readTempInput(sensor.chip, sensor.feat)) {
            value = v;
        }
    }
    return value;
}

[[nodiscard]] std::optional<double> maxTemp(const std::vector<TempSensor>& sensors) {
    double maxValue = -1.0;
    for (const TempSensor& sensor : sensors) {
        if (const auto v = readTempInput(sensor.chip, sensor.feat)) {
            maxValue = std::max(maxValue, *v);
        }
    }
    if (maxValue >= 0.0) {
        return maxValue;
    }
    return std::nullopt;
}

} // namespace

void ensureInit() {
    std::call_once(g_initFlag, doInit);
}

std::optional<double> cpuPackageTemp() {
    ensureInit();
    if (!g_initOk.load(std::memory_order_acquire)) {
        return std::nullopt;
    }

    const std::scoped_lock lock(g_cacheMutex);
    const bool haveCpu = !g_cpuPrimary.empty() || !g_cpuFallback.empty();
    if (!haveCpu || dueForRescan(g_cpuScanned, g_cpuScannedAt))
        cacheCpuSensors();

    if (auto primary = lastTemp(g_cpuPrimary))
        return primary;
    if (auto fallback = lastTemp(g_cpuFallback))
        return fallback;

    // A cached chip can disappear after the first match. Rescan once
    // on that miss; an empty scan already retries on the next tick.
    if (haveCpu) {
        cacheCpuSensors();
        if (auto primary = lastTemp(g_cpuPrimary))
            return primary;
        return lastTemp(g_cpuFallback);
    }
    return std::nullopt;
}

std::optional<double> gpuPciAverageTemp() {
    ensureInit();
    if (!g_initOk.load(std::memory_order_acquire)) {
        return std::nullopt;
    }

    // Prefer the maximum primary GPU temperature across all PCI GPU devices;
    // if none found, fall back to the maximum fallback sensor.
    const std::scoped_lock lock(g_cacheMutex);
    const bool haveGpu = !g_gpuPrimary.empty() || !g_gpuFallback.empty();
    if (!haveGpu || dueForRescan(g_gpuScanned, g_gpuScannedAt))
        cacheGpuSensors();

    if (auto primary = maxTemp(g_gpuPrimary))
        return primary;
    if (auto fallback = maxTemp(g_gpuFallback))
        return fallback;

    if (haveGpu) {
        cacheGpuSensors();
        if (auto primary = maxTemp(g_gpuPrimary))
            return primary;
        return maxTemp(g_gpuFallback);
    }
    return std::nullopt;
}

} // namespace caelestia::services::sensorslib
