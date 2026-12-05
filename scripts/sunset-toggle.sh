#!/bin/bash
# Narcisus: toggle night light (hyprsunset).

TEMP=3500

if pgrep -x hyprsunset >/dev/null; then
  pkill -x hyprsunset
else
  hyprsunset -t "$TEMP" >/dev/null 2>&1 &
  disown
fi
