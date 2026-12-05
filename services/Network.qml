pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Connection status from `nmcli monitor` (event-driven).
// nmcli status is only queried when NetworkManager reports a change.
Singleton {
    id: root

    property string type: "none"   // "wifi" | "ethernet" | "none"
    property string name: ""
    property bool wifiEnabled: true

    function openSettings() {
        Quickshell.execDetached(["kitty", "-e", "nmtui"]);
    }

    function setWifi(on) {
        wifiEnabled = on;   // optimistic, monitor will confirm
        Quickshell.execDetached(["nmcli", "radio", "wifi", on ? "on" : "off"]);
    }

    function setAllRadios(on) {
        wifiEnabled = on;
        Quickshell.execDetached(["nmcli", "radio", "all", on ? "on" : "off"]);
    }

    function parse(text) {
        let t = "none", n = "";
        for (const line of text.trim().split("\n")) {
            if (line.startsWith("RADIO:")) {
                wifiEnabled = line.slice(6).trim() === "enabled";
                continue;
            }
            const parts = line.split(":");
            const conn = parts.slice(2).join(":").replace(/\\:/g, ":");
            if (t === "none" && parts[1] === "connected" && (parts[0] === "wifi" || parts[0] === "ethernet")) {
                t = parts[0];
                n = conn;
            }
        }
        type = t;
        name = n;
    }

    Process {
        id: monitor
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: debounce.restart()
        }
        onExited: retry.start()
    }

    // nmcli monitor sends many lines at once; wait until it settles.
    Timer {
        id: debounce
        interval: 400
        onTriggered: query.running = true
    }

    Timer {
        id: retry
        interval: 5000
        onTriggered: monitor.running = true
    }

    Process {
        id: query
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE,CONNECTION device status; echo \"RADIO:$(nmcli -t radio wifi)\""]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }
}
