#!/bin/sh
set -eu

case "${1:-}" in
    lock) target=tahoeLock ;;
    launcher|applications|settings|clipboard|emojis|capture|files) target=tahoe ;;
    *) exit 2 ;;
esac
action=$1

shell_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
call() {
    response=$(qs -p "$shell_dir/shell.qml" ipc call "$target" "$action" 2>&1) || {
        printf '%s\n' "$response" >&2
        return 1
    }
    case "$response" in
        *"Not ready to accept queries yet."*) return 1 ;;
    esac
}

if call >/dev/null 2>&1; then
    exit 0
fi

qs -n -d -p "$shell_dir/shell.qml" || true
last_spawn=$(date +%s)
attempt=0
while [ "$attempt" -lt 300 ]; do
    sleep 0.1
    if call >/dev/null 2>&1; then
        exit 0
    fi
    # A previous instance can hold the config path for a while as it shuts
    # down: the spawn above is refused ("already running") and nothing gets
    # started. Once no instance process is alive, offer the start again —
    # but not sooner than 4 s after the last one, since a fresh daemon
    # registers within that window.
    now=$(date +%s)
    if ! qs list -p "$shell_dir/shell.qml" 2>/dev/null | grep -q '^Instance ' \
        && [ $((now - last_spawn)) -ge 4 ]; then
        qs -n -d -p "$shell_dir/shell.qml" >/dev/null 2>&1 || true
        last_spawn=$now
    fi
    attempt=$((attempt + 1))
done

call
