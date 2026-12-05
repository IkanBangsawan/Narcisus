#!/usr/bin/env bash
# Narcisus: screenshot finisher.
# The capture UI is the shell overlay (modules/screenshot/ShotOverlay.qml): it freezes
# the screen, lets you pick Region / Window / Fullscreen and annotate, then renders the
# result and calls this script with what to do with it:
#
#   screenshot.sh copy  FILE   copy to the clipboard (wl-copy)
#   screenshot.sh save  FILE   save to ~/Pictures/Screenshots/Screenshot_YYYYMMDD_HHMMSS.png
#   screenshot.sh satty FILE   open in satty for heavier editing (Copy / Save happen there)
#
# Every finished shot plays a shutter "cekrek" (pw-play / paplay) and a notification.
# FILE is a temporary file in $XDG_RUNTIME_DIR; it is removed here.
#
# Old entry points still work and just open the overlay:
#   screenshot.sh [open|region|window|fullscreen]
#
# Needs: grim (overlay), wl-clipboard, libnotify; optional: satty, sound-theme-freedesktop

set -u

ACTION="${1:-open}"
FILE="${2:-}"
SELF="$(readlink -f "$0")"
DIR="$HOME/Pictures/Screenshots"
CFG="$HOME/.config/narcisus"
SOUND_OGA="/usr/share/sounds/freedesktop/stereo/camera-shutter.oga"
SOUND_WAV="$CFG/shutter.wav"

# ── internal helper: satty's copy command (marks that a copy happened) ──
if [ "$ACTION" = "__copy" ]; then
    wl-copy --type image/png && : >"$FILE"
    exit $?
fi

# ── shutter sound ──
make_wav() {
    # ~0.2 s mechanical "cekrek": two short noise clicks. Python stdlib only.
    python3 - "$SOUND_WAV" <<'PY' 2>/dev/null
import sys, wave, struct, random, math
rate = 44100
def click(n, amp):
    return [int(32767 * amp * random.uniform(-1, 1) * math.exp(-6.0 * i / n)) for i in range(n)]
random.seed(7)
data = click(int(rate * 0.035), 0.9) + [0] * int(rate * 0.06) + click(int(rate * 0.05), 0.7)
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
    w.writeframes(b"".join(struct.pack("<h", s) for s in data))
PY
}

shutter() {
    local f=""
    if [ -f "$SOUND_OGA" ]; then
        f="$SOUND_OGA"
    else
        [ -f "$SOUND_WAV" ] || { mkdir -p "$CFG"; make_wav; }
        [ -f "$SOUND_WAV" ] && f="$SOUND_WAV"
    fi
    [ -n "$f" ] || return 0
    if command -v pw-play >/dev/null 2>&1; then pw-play "$f" >/dev/null 2>&1 &
    elif command -v paplay >/dev/null 2>&1; then paplay "$f" >/dev/null 2>&1 &
    elif command -v aplay >/dev/null 2>&1 && [ "${f##*.}" = wav ]; then aplay -q "$f" >/dev/null 2>&1 &
    fi
    disown 2>/dev/null || true
}

notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a Narcisus -t 2500 -i "${3:-camera-photo}" "$1" "$2" >/dev/null 2>&1 || true
}

fail() {
    notify "Screenshot" "$1" dialog-error
    echo "$1" >&2
    [ -n "$FILE" ] && rm -f "$FILE"
    exit 1
}

# ── old entry points: open the overlay ──
case "$ACTION" in
    open|pick|region|window|fullscreen)
        [ "$ACTION" = pick ] && ACTION=open
        exec qs -p "$HOME/Narcisus" ipc call screenshot "$ACTION"
        ;;
    copy|save|satty) ;;
    *) echo "usage: $0 copy|save|satty FILE   (or: open|region|window|fullscreen)" >&2; exit 2 ;;
esac

[ -n "$FILE" ] && [ -s "$FILE" ] || fail "Nothing to save (empty capture)"

mkdir -p "$DIR"
OUT="$DIR/Screenshot_$(date +%Y%m%d_%H%M%S).png"

case "$ACTION" in
    copy)
        command -v wl-copy >/dev/null 2>&1 || fail "Missing: wl-copy (wl-clipboard)"
        # Shutter first: the click should land right as the overlay vanishes.
        shutter
        wl-copy --type image/png <"$FILE" || fail "Could not copy to the clipboard"
        # Keep a copy for the notification preview until it has been shown.
        PREVIEW="${FILE%.png}-preview.png"
        mv "$FILE" "$PREVIEW"
        notify "Screenshot copied" "On the clipboard" "$PREVIEW"
        ( sleep 5; rm -f "$PREVIEW" ) >/dev/null 2>&1 &
        disown 2>/dev/null || true
        ;;
    save)
        shutter
        mv "$FILE" "$OUT" || fail "Could not write $OUT"
        notify "Screenshot saved" "$(basename "$OUT")" "$OUT"
        ;;
    satty)
        if ! command -v satty >/dev/null 2>&1; then
            # No satty: keep the shot instead of losing it.
            shutter
            mv "$FILE" "$OUT" && notify "Screenshot saved (satty not installed)" "$(basename "$OUT")" "$OUT"
            exit 0
        fi
        MARK="$(mktemp -u)"
        trap 'rm -f "$FILE" "$MARK"' EXIT
        satty --filename "$FILE" \
              --output-filename "$OUT" \
              --copy-command "bash $(printf %q "$SELF") __copy $(printf %q "$MARK")" \
              --early-exit \
              --save-after-copy \
              --disable-notifications \
              >/dev/null 2>&1
        if [ -s "$OUT" ] || [ -e "$MARK" ]; then
            shutter
            if [ -s "$OUT" ] && [ -e "$MARK" ]; then notify "Screenshot saved and copied" "$(basename "$OUT")" "$OUT"
            elif [ -s "$OUT" ]; then notify "Screenshot saved" "$(basename "$OUT")" "$OUT"
            else notify "Screenshot copied" "On the clipboard"
            fi
        fi
        ;;
esac
exit 0
