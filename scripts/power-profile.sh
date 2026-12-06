#!/usr/bin/env bash
# Narcisus: read / cycle the power profile through power-profiles-daemon.
#   power-profile.sh          -> prints the active profile
#   power-profile.sh toggle   -> power-saver -> balanced -> performance -> ..., prints the new one

CURRENT=$(powerprofilesctl get 2>/dev/null) || exit 1

if [ "$1" == "toggle" ]; then
    case "$CURRENT" in
        power-saver) NEXT="balanced" ;;
        balanced)    NEXT="performance" ;;
        *)           NEXT="power-saver" ;;
    esac
    # "performance" is missing on some hardware: fall back to the next one.
    if powerprofilesctl set "$NEXT" 2>/dev/null; then
        CURRENT="$NEXT"
    elif [ "$NEXT" == "performance" ] && powerprofilesctl set power-saver 2>/dev/null; then
        CURRENT="power-saver"
    fi
fi

echo "$CURRENT"
