#pragma once

namespace caelestia::port {

struct EffectsState {
    bool blur = true;
    double animationFactor = 1.0;
};

/// The compositor-facing half of the effects noun. The port owns snapshots,
/// tokens and QML policy; an adapter only reads and writes the live state.
class EffectsBackend {
public:
    virtual ~EffectsBackend() = default;

    virtual bool read(EffectsState& state) const = 0;
    virtual bool write(const EffectsState& state) = 0;
    virtual bool reload() = 0;
};

/// The KDE adapter: KWin's blur plugin and KDE's animation duration, with a
/// best-effort KWin reconfigure after a write.
class KwinEffectsBackend final : public EffectsBackend {
public:
    bool read(EffectsState& state) const override;
    bool write(const EffectsState& state) override;
    bool reload() override;
};

} // namespace caelestia::port
