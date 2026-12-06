#!/bin/sh
# Command-line front end for the wallpaper. Quickshell draws it and builds the
# colours itself (services/WallpaperState.qml); this only forwards the request.
#   wallpaper.sh set <image>
#   wallpaper.sh random
#   wallpaper.sh restore     (no-op: the shell restores it when it starts)
SHELL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
[ -d "$HOME/Narcisus" ] && SHELL_DIR="$HOME/Narcisus"

case "$1" in
    set)
        [ -f "$2" ] || { echo "No such file: $2" >&2; exit 1; }
        exec qs -p "$SHELL_DIR" ipc call wallpaper set "$(realpath -s -- "$2")"
        ;;
    random) exec qs -p "$SHELL_DIR" ipc call wallpaper random ;;
    restore) exit 0 ;;
    *) echo "usage: $0 set <image> | random | restore" >&2; exit 1 ;;
esac
