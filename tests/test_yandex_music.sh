#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAYERS="$REPO_ROOT/shell/services/Players.qml"
SERVICES_PAGE="$REPO_ROOT/shell/modules/nexus/pages/ServicesPage.qml"

test_yandex_music_has_a_friendly_identity() {
    local players
    players="$(cat "$PLAYERS")"

    assert_contains "$players" '.replace(/[^a-z0-9]/g, "") === "yandexmusic"' \
        "the MPRIS identity YandexMusic is recognised"
    assert_contains "$players" 'return "Yandex Music";' \
        "and displayed with a space, like other player names"
    assert_contains "$players" '"Yandex Music"]' \
        "its per-app volume is handled like the other players"
}

test_installed_yandex_music_is_offered_before_it_runs() {
    local players page

    players="$(cat "$PLAYERS")"
    page="$(cat "$SERVICES_PAGE")"

    assert_contains "$players" 'desktopId: "yandexmusic"' \
        "the desktop entry is how an installed player is found"
    assert_contains "$players" 'function appInstalled' \
        "without depending on a running MPRIS service"
    assert_contains "$players" 'DesktopEntries.applications?.values' \
        "by asking the installed desktop entries"
    assert_contains "$page" '...Players.installedPlayerIdentities' \
        "the default-player menu includes installed players as well as open ones"
}

run_tests
