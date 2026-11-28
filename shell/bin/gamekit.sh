#!/bin/sh
set -eu

gamekit="${XDG_CONFIG_HOME:-$HOME/.config}/tahow-shell/bin/gamekit"
if [ ! -x "$gamekit" ]; then
    command -v notify-send >/dev/null 2>&1 && notify-send "Tahow Gamekit" "Gamekit is not installed; rerun the Tahow installer."
    exit 1
fi

if command -v kitty >/dev/null 2>&1; then exec kitty --hold "$gamekit" tui; fi
if command -v foot >/dev/null 2>&1; then exec foot -e "$gamekit" tui; fi
if command -v konsole >/dev/null 2>&1; then exec konsole -e "$gamekit" tui; fi
if command -v xdg-terminal-exec >/dev/null 2>&1; then exec xdg-terminal-exec "$gamekit" tui; fi
if command -v xterm >/dev/null 2>&1; then exec xterm -e "$gamekit" tui; fi
command -v notify-send >/dev/null 2>&1 && notify-send "Tahow Gamekit" "Install a terminal emulator to open Gamekit."
exit 1
