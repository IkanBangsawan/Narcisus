#!/bin/sh
# Set the wallpaper AND the shell colours.
#   wallpaper.sh set <image>
#   wallpaper.sh random
# Backend: awww (default), else swww, else swaybg.
DIR="${NARCISUS_WALLS:-$HOME/.config/walls}"
STATE="$HOME/.config/narcisus"
HERE="$(cd "$(dirname "$0")" && pwd)"

case "$1" in
    set) IMG="$2" ;;
    random)
        IMG="$(find -L "$DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | shuf -n1)"
        ;;
    *) echo "usage: $0 set <image> | random" >&2; exit 1 ;;
esac

if [ -z "$IMG" ] || [ ! -f "$IMG" ]; then
    echo "No wallpaper found ($DIR)" >&2
    exit 1
fi

mkdir -p "$STATE"
printf '%s\n' "$IMG" > "$STATE/wallpaper"

# Colours first, in parallel: the shell repaints while the transition runs.
python3 "$HERE/palette.py" generate "$IMG" &

if command -v awww >/dev/null 2>&1; then
    pgrep -x awww-daemon >/dev/null || { awww-daemon >/dev/null 2>&1 & sleep 0.5; }
    awww img "$IMG" --transition-fps 240 --transition-type grow --transition-duration 1.5
elif command -v swww >/dev/null 2>&1; then
    pgrep -x swww-daemon >/dev/null || { swww-daemon >/dev/null 2>&1 & sleep 0.5; }
    swww img "$IMG" --transition-type grow --transition-duration 1.5
elif command -v swaybg >/dev/null 2>&1; then
    pkill -x swaybg
    setsid swaybg -i "$IMG" -m fill >/dev/null 2>&1 &
fi

wait
