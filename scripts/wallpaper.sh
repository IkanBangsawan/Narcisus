#!/bin/sh
# Set the wallpaper AND the shell colours.
#   wallpaper.sh set <image>
#   wallpaper.sh random
#   wallpaper.sh restore     (login: put the last wallpaper back, no new colours)
# Backend: awww (default), else swww, else swaybg.
DIR="${NARCISUS_WALLS:-$HOME/.config/walls}"
STATE="$HOME/.config/narcisus"
HERE="$(cd "$(dirname "$0")" && pwd)"

random_image() {
    find -L "$DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | shuf -n1
}

RESTORE=""
TYPE="grow"

case "$1" in
    set) IMG="$2" ;;
    random) IMG="$(random_image)" ;;
    restore)
        # The palette of that wallpaper is already saved, so only the image is
        # redrawn. First run (nothing saved yet): fall back to a random one.
        IMG="$(cat "$STATE/wallpaper" 2>/dev/null)"
        if [ -f "$IMG" ]; then
            RESTORE=1
            TYPE="none"
        else
            IMG="$(random_image)"
        fi
        ;;
    *) echo "usage: $0 set <image> | random | restore" >&2; exit 1 ;;
esac

if [ -z "$IMG" ] || [ ! -f "$IMG" ]; then
    echo "No wallpaper found ($DIR)" >&2
    exit 1
fi

mkdir -p "$STATE"
printf '%s\n' "$IMG" > "$STATE/wallpaper"

# Colours first, in parallel: the shell repaints while the transition runs.
[ -n "$RESTORE" ] || python3 "$HERE/palette.py" generate "$IMG" &

if command -v awww >/dev/null 2>&1; then
    pgrep -x awww-daemon >/dev/null || { awww-daemon >/dev/null 2>&1 & sleep 0.5; }
    awww img "$IMG" --transition-fps 240 --transition-type "$TYPE" --transition-duration 1.5
elif command -v swww >/dev/null 2>&1; then
    pgrep -x swww-daemon >/dev/null || { swww-daemon >/dev/null 2>&1 & sleep 0.5; }
    swww img "$IMG" --transition-type "$TYPE" --transition-duration 1.5
elif command -v swaybg >/dev/null 2>&1; then
    pkill -x swaybg
    setsid swaybg -i "$IMG" -m fill >/dev/null 2>&1 &
fi

wait
