#!/usr/bin/env bash
# Narcisus: airplane mode (Wi-Fi + Bluetooth). The notification goes through mako.

WIFI_STATE=$(nmcli -t -f WIFI g)

if [ "$WIFI_STATE" = "enabled" ]; then
    nmcli radio all off
    bluetoothctl power off
    notify-send "Airplane Mode" "Wi-Fi & Bluetooth OFF"
else
    nmcli radio all on
    bluetoothctl power on
    notify-send "Airplane Mode" "Wi-Fi & Bluetooth ON"
fi
