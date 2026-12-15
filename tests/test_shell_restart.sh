#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IPC_BIN="$REPO_ROOT/src/bin/caelestia-shell-ipc"

prepare() {
    local tmp="$1"

    mkdir -p "$tmp/bin"
    : > "$tmp/shell.qml"
}

test_restart_prefers_the_login_unit() {
    local tmp stub calls out status
    tmp="$(new_tmpdir)"
    prepare "$tmp"
    stub="$tmp/bin"
    calls="$tmp/calls.log"

    stub_bin "$stub" systemctl "printf 'systemctl %s\n' \"\$*\" >> '$calls'
if [[ \"\$*\" == *'is-active caelestia-shell.service'* ]]; then echo active; exit 0; fi
if [[ \"\$*\" == *'is-active caelestia-shell-start.service'* ]]; then echo inactive; exit 3; fi
exit 0"
    stub_bin "$stub" quickshell "printf 'quickshell %s\n' \"\$*\" >> '$calls'"

    out="$(PATH="$stub:$PATH" CAELESTIA_SHELL_CONFIG="$tmp/shell.qml" bash "$IPC_BIN" restart 2>&1)"
    status=$?

    assert_status 0 "$status" "restart should succeed through systemd"
    assert_contains "$(calls_to "$calls" systemctl)" "--user restart caelestia-shell.service" \
        "the login unit is restarted instead of asking the shell to exit through IPC"
    assert_eq "" "$(calls_to "$calls" quickshell)" \
        "a possibly wedged shell is not asked to handle its own stop"
    assert_eq "" "$out" "the restart reports no error"
}

test_restart_also_handles_the_transient_start_unit() {
    local tmp stub calls status
    tmp="$(new_tmpdir)"
    prepare "$tmp"
    stub="$tmp/bin"
    calls="$tmp/calls.log"

    stub_bin "$stub" systemctl "printf 'systemctl %s\n' \"\$*\" >> '$calls'
if [[ \"\$*\" == *'is-active caelestia-shell.service'* ]]; then echo inactive; exit 3; fi
if [[ \"\$*\" == *'is-active caelestia-shell-start.service'* ]]; then echo active; exit 0; fi
exit 0"
    stub_bin "$stub" quickshell "exit 0"

    PATH="$stub:$PATH" CAELESTIA_SHELL_CONFIG="$tmp/shell.qml" bash "$IPC_BIN" restart >/dev/null 2>&1
    status=$?

    assert_status 0 "$status" "restart should succeed through the transient unit"
    assert_contains "$(calls_to "$calls" systemctl)" "--user restart caelestia-shell-start.service" \
        "a shell started by the CLI is restarted through its own unit"
}

test_restart_escalates_when_ipc_cannot_stop_the_shell() {
    local tmp stub calls target out status
    tmp="$(new_tmpdir)"
    prepare "$tmp"
    stub="$tmp/bin"
    calls="$tmp/calls.log"

    "$(command -v sleep)" 300 &
    target=$!
    printf '%s\n' "$target" > "$tmp/target.pid"

    stub_bin "$stub" systemctl "printf 'systemctl %s\n' \"\$*\" >> '$calls'
if [[ \"\$*\" == *'is-active'* ]]; then echo inactive; exit 3; fi
exit 0"
    stub_bin "$stub" systemd-run "printf 'systemd-run %s\n' \"\$*\" >> '$calls'"
    stub_bin "$stub" quickshell "printf 'quickshell %s\n' \"\$*\" >> '$calls'
exit 0"
    # The shell ignores its IPC kill; only a signal from the restart path can stop it.
    stub_bin "$stub" pgrep "if kill -0 \"\$(cat '$tmp/target.pid')\" 2>/dev/null; then cat '$tmp/target.pid'; exit 0; fi
exit 1"
    # Keep the polling loops fast while still letting the signalled process exit.
    stub_bin "$stub" sleep "/bin/sleep 0.01"

    out="$(PATH="$stub:$PATH" CAELESTIA_SHELL_CONFIG="$tmp/shell.qml" bash "$IPC_BIN" restart 2>&1)"
    status=$?
    wait "$target" 2>/dev/null || true

    assert_status 0 "$status" "restart should recover a shell that ignores IPC"
    assert_contains "$(calls_to "$calls" quickshell)" "kill" \
        "the graceful IPC stop is still attempted first"
    assert_contains "$(calls_to "$calls" systemd-run)" "--unit=caelestia-shell-start" \
        "the shell is started again after the forced stop"
    assert_eq "" "$out" "the restart reports no error once the shell stops"
}

test_the_restart_path_has_no_quit_ipc_subcommand() {
    # Quickshell's ipc command only has show/call/wait/listen/prop; sending it
    # `quit` fails before it could ever reach the shell.
    assert_file_not_contains "$IPC_BIN" '_qs_ipc quit' \
        "stopping must use qs kill or the systemd unit, not an invented ipc subcommand"
}

run_tests
