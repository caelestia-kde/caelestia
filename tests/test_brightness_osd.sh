#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WATCHER_HPP="$REPO_ROOT/shell/plugin/src/Caelestia/Services/brightnesswatcher.hpp"
WATCHER_CPP="$REPO_ROOT/shell/plugin/src/Caelestia/Services/brightnesswatcher.cpp"
BRIGHTNESS_QML="$REPO_ROOT/shell/services/Brightness.qml"
WRAPPER_QML="$REPO_ROOT/shell/modules/osd/Wrapper.qml"
FLOATING_QML="$REPO_ROOT/shell/modules/osd/floating/FloatingOsd.qml"

test_watcher_tracks_auto_brightness_and_dbus_sources() {
    local hpp cpp
    hpp="$(cat "$WATCHER_HPP")"
    cpp="$(cat "$WATCHER_CPP")"

    assert_contains "$hpp" 'kde_output_device_v2_auto_brightness(uint32_t enabled) override;' \
        "KdeOutputDevice overrides Wayland auto_brightness event"
    assert_contains "$hpp" 'kde_output_device_v2_done() override;' \
        "KdeOutputDevice waits for Wayland done frames before emitting updates"
    assert_contains "$hpp" 'void brightnessChanged(const QString& outputName, qreal value, bool interactive);' \
        "BrightnessWatcher annotates brightnessChanged with interactive flag"
    assert_contains "$hpp" 'void brightnessOsdRequested(const QString& outputName);' \
        "BrightnessWatcher exposes retroactive OSD promotion signal"
    assert_contains "$cpp" 'QStringLiteral("org.kde.ScreenBrightness")' \
        "BrightnessWatcher subscribes to PowerDevil ScreenBrightness D-Bus signals"
    assert_contains "$cpp" 'QStringLiteral("brightness_key")' \
        "BrightnessWatcher recognizes PowerDevil brightness key context as interactive"
}

test_brightness_service_separates_value_sync_from_osd_trigger() {
    local service
    service="$(cat "$BRIGHTNESS_QML")"

    assert_contains "$service" 'signal osdRequested()' \
        "Monitor exposes a dedicated osdRequested signal for interactive changes"
    assert_contains "$service" 'function syncExternalBrightness(value: real, interactive: bool): void' \
        "External brightness updates gate OSD triggering on interactive"
    assert_contains "$service" 'function onBrightnessChanged(outputName: string, value: real, interactive: bool): void' \
        "Brightness service consumes interactive flag from BrightnessWatcher"
    assert_contains "$service" 'function onBrightnessOsdRequested(outputName: string): void' \
        "Brightness service forwards retroactive interactive OSD requests"
}

test_osd_wrappers_only_animate_on_interactive_brightness_changes() {
    local wrapper floating
    wrapper="$(cat "$WRAPPER_QML")"
    floating="$(cat "$FLOATING_QML")"

    assert_contains "$wrapper" 'function onOsdRequested(): void' \
        "Edge OSD opens only on interactive brightness requests"
    assert_contains "$wrapper" 'if (Config.osd.enableBrightness)' \
        "Edge OSD respects Config.osd.enableBrightness before showing"
    assert_contains "$floating" 'function onOsdRequested(): void' \
        "Floating OSD triggers only on interactive brightness requests"

    # Passive brightness updates in Wrapper.qml must not call root.show().
    local passive_block
    passive_block="$(awk '/function onBrightnessChanged/,/\}/' "$WRAPPER_QML")"
    assert_not_contains "$passive_block" 'root.show()' \
        "Passive brightness sync in Wrapper.qml does not trigger sidebar animation"

    # Passive brightness updates in FloatingOsd.qml must not call root.trigger().
    local floating_passive_block
    floating_passive_block="$(awk '/function onBrightnessChanged/,/^    \}/' "$FLOATING_QML" | head -n 8)"
    assert_not_contains "$floating_passive_block" 'root.trigger(' \
        "Passive brightness sync in FloatingOsd.qml does not trigger floating OSD animation"
}

run_tests
