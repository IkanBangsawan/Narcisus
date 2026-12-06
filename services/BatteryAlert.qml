pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Battery alerts, replacing the old `batterynotify` shell loop (it woke up every
// 30 s). Here nothing is polled: UPower signals (D-Bus) call check() only when
// the percentage or the charger changes, and a notification goes out through
// notify-send, so mako stays the one notification daemon.
//   - charger plugged / unplugged        -> low-urgency toast
//   - discharging at or below minLevel   -> critical toast, again every 5 % lower
//   - charging at or above maxLevel      -> toast, again every 5 % higher
// The "visualctl" category is the bottom-centre style in ~/.config/mako/config.
Singleton {
    id: root

    property int minLevel: 40
    property int maxLevel: 90

    readonly property var dev: UPower.displayDevice
    readonly property bool present: dev?.isLaptopBattery ?? false
    readonly property real pct: {
        const p = dev?.percentage ?? 0;
        return p > 1 ? p : p * 100;   // some versions report 0..1
    }

    property bool seeded: false
    property int lastBucket: -1

    // Called once from shell.qml so the singleton exists (and starts listening).
    function init() {
        seeded = true;
        check();
    }

    function toast(urgency, title, body) {
        Quickshell.execDetached(["notify-send", "-c", "visualctl", "-u", urgency, title, body]);
    }

    function check() {
        if (!seeded || !present) return;
        const cur = Math.round(pct);

        if (UPower.onBattery) {
            if (cur > root.minLevel) return;
            const bucket = Math.floor((cur - 1) / 5) * 5;
            if (bucket === lastBucket) return;
            lastBucket = bucket;
            toast("critical", "Low Battery Level", "Battery is at " + cur + "%. Please plug in the charger.");
        } else {
            if (cur < root.maxLevel) return;
            const bucket = Math.floor(cur / 5) * 5;
            if (bucket === lastBucket) return;
            lastBucket = bucket;
            toast("normal", "High Battery Level", "Battery is at " + cur + "%. Charge limit reached.");
        }
    }

    Connections {
        target: UPower
        function onOnBatteryChanged() {
            if (!root.seeded || !root.present) return;
            root.lastBucket = -1;
            const cur = Math.round(root.pct);
            if (UPower.onBattery)
                root.toast("low", "Power Disconnected", "Running on battery (" + cur + "%).");
            else
                root.toast("low", "Power Connected", "Charger plugged in (" + cur + "%).");
            root.check();
        }
    }

    Connections {
        target: root.dev
        function onPercentageChanged() { root.check(); }
    }
}
