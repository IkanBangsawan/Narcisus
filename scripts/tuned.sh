#!/usr/bin/env bash
# Narcisus: cycle the tuned profile (powersave -> balanced -> throughput-performance).
# Moved from ~/.config/waybar/scripts so Narcisus does not depend on waybar.

PROFILES=("powersave" "balanced" "throughput-performance")
CURRENT=$(tuned-adm active | awk -F': ' '{print $2}')

if [ "$1" == "toggle" ]; then
    NEXT_INDEX=0
    for i in "${!PROFILES[@]}"; do
        if [[ "${PROFILES[$i]}" == "$CURRENT" ]]; then
            NEXT_INDEX=$(( (i + 1) % ${#PROFILES[@]} ))
            break
        fi
    done
    tuned-adm profile "${PROFILES[$NEXT_INDEX]}"
    CURRENT="${PROFILES[$NEXT_INDEX]}"
fi

echo "$CURRENT"
