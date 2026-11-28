#!/bin/sh
# Tahow Shell launcher — starts the shell detached from any terminal.
#
# Running quickshell as a plain background job (`qs -p ... &`) makes it part of
# the calling shell's session: the first `exit` warns about active jobs and the
# second one sends SIGHUP, taking the whole desktop shell down with it.
# `--daemonize` detaches with setsid and `--no-duplicate` makes repeated calls
# (Hyprland exec-once, autostart hooks, keybinds) safe and idempotent.
set -eu

shell_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
config="$shell_dir/shell.qml"

if command -v qs >/dev/null 2>&1; then
    qs_bin=qs
elif command -v quickshell >/dev/null 2>&1; then
    qs_bin=quickshell
else
    printf 'start-shell: quickshell (qs) not found in PATH\n' >&2
    exit 127
fi

# A serving instance is one that answers IPC. `qs list` reports any instance
# whose process is alive — including one that is mid-shutdown — and its exit
# code says nothing at all, so neither signal can decide alone.
running() {
    "$qs_bin" -p "$config" ipc show >/dev/null 2>&1
}

# An instance that was just killed keeps serving IPC for a few hundred
# milliseconds while it shuts down, so a single positive answer says
# nothing. Trust it only when it is still there a second later: a healthy
# instance keeps answering, a dying one goes dark. Measured shutdown is
# ~0.3 s, so 1 s covers it with margin.
settled() {
    running || return 1
    sleep 1
    running
}

alive() {
    "$qs_bin" list -p "$config" 2>/dev/null | grep -q '^Instance '
}

if settled; then
    exit 0
fi

icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/Tahow-WhiteSur/index.theme"
if [ -z "${QS_ICON_THEME:-}" ] && [ -f "$icons" ]; then
    export QS_ICON_THEME=Tahow-WhiteSur
fi

daemonize() {
    if "$qs_bin" --help 2>&1 | grep -q -- '--daemonize'; then
        "$qs_bin" -n -d -p "$config" >/dev/null 2>&1 || true
    else
        # Older builds: a session of our own is what protects the shell from the
        # caller's terminal, so `setsid` is required here rather than `disown`.
        setsid "$qs_bin" -n -p "$config" >/dev/null 2>&1 </dev/null &
    fi
}

# Starting is a small state machine, because the previous instance may still
# be shutting down: for a while its process is alive (so `qs list` reports it
# and `-n` refuses with "An instance of this configuration is already
# running.") but it no longer serves IPC. So: finish as soon as an instance
# answers IPC, keep waiting while something is alive (it is either starting
# up or shutting down — spawning a competitor would race it), and (re)start
# only when nothing is alive. A healthy start registers and begins serving
# in about a second, so the 5 s re-arm delay never double-spawns.
last_spawn=0
deadline=$(( $(date +%s) + 60 ))
while [ "$(date +%s)" -lt "$deadline" ]; do
    if settled; then
        exit 0
    fi
    now=$(date +%s)
    if ! alive && [ $((now - last_spawn)) -ge 5 ]; then
        daemonize
        last_spawn=$now
    fi
    sleep 0.25
done

printf 'start-shell: Tahow Shell did not start; check `%s log`\n' "$qs_bin" >&2
exit 1
