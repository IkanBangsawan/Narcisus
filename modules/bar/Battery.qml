import QtQuick
import Quickshell.Services.UPower
import qs.config
import qs.components

// Native UPower over D-Bus (signals, no polling). Hidden if there is no battery.
Row {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property real pct: {
        const p = dev?.percentage ?? 0;
        return p > 1 ? p : p * 100;   // guard: some versions report 0..1
    }
    readonly property bool charging: dev?.state === UPowerDeviceState.Charging
        || dev?.state === UPowerDeviceState.FullyCharged

    readonly property var icons: ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]

    visible: dev?.isLaptopBattery ?? false
    spacing: 5

    Txt {
        font.pixelSize: Theme.iconSize
        text: root.charging ? "󰂄" : root.icons[Math.min(10, Math.floor(root.pct / 10))]
        color: root.charging ? Theme.good
            : root.pct <= 15 ? Theme.bad
            : root.pct <= 30 ? Theme.warn : Theme.text
    }

    Txt {
        text: Math.round(root.pct) + "%"
    }
}
