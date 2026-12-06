pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// System state that has no event source: power profile (power-profiles-daemon),
// focus mode (mako), night light, brightness, wallpaper.
// Queried ONCE when the dashboard opens (refresh()), not polled.
Singleton {
    id: root

    property string profile: ""      // powerprofilesctl profile: power-saver | balanced | performance
    property bool dnd: false         // mako mode do-not-disturb
    property bool night: false       // hyprsunset
    property int brightness: -1      // %; -1 = no backlight
    property string wallpaper: ""    // path of the current wallpaper (awww)

    // Bundled with Narcisus (scripts/), no longer read from ~/.config/waybar.
    readonly property string scripts: Quickshell.shellPath("scripts/")
    readonly property alias profileBusy: profileProc.running

    readonly property string profileLabel: profile === "" ? "Unavailable"
        : profile === "power-saver" ? "Battery"
        : profile === "performance" ? "Performance"
        : profile === "balanced" ? "Balanced" : profile

    function refresh() {
        query.running = true;
    }

    function parse(text) {
        for (const line of text.split("\n")) {
            const i = line.indexOf(":");
            if (i < 0) continue;
            const k = line.slice(0, i), v = line.slice(i + 1).trim();
            if (k === "PROFILE") {
                profile = v;
                syncMode(v);
            }
            else if (k === "MODE") dnd = v.includes("do-not-disturb");
            else if (k === "NIGHT") night = v === "1";
            else if (k === "BRIGHT") brightness = v === "" ? -1 : parseInt(v);
            else if (k === "WALL") wallpaper = v;
        }
    }

    // Performance mode (Settings window)

    // Prefs.perfMode ids (kept, so saved settings and the Battery-mode effects
    // elsewhere in the shell keep working) -> powerprofilesctl profile names.
    readonly property var ppdNames: ({
        powersave: "power-saver", balanced: "balanced", performance: "performance"
    })
    readonly property alias modeBusy: modeProc.running
    property string _applying: ""

    // Keep the mode in step with changes made elsewhere (powerprofilesctl, Power tile).
    function syncMode(v) {
        if (modeProc.running) return;
        for (const mode in ppdNames)
            if (ppdNames[mode] === v) Prefs.perfMode = mode;
    }

    function setPerfMode(mode) {
        Prefs.perfMode = mode;
        if (!modeProc.running) applyMode();
    }

    function applyMode() {
        _applying = Prefs.perfMode;
        modeProc.command = ["powerprofilesctl", "set", ppdNames[_applying]];
        modeProc.running = true;
    }

    Process {
        id: modeProc
        // Another mode was picked while switching: apply that one next.
        onExited: Qt.callLater(() => {
            if (Prefs.perfMode !== root._applying) root.applyMode();
            else query.running = true;
        })
    }

    // UPower signal, no polling: charger plugged / unplugged -> powerprofilesctl set.
    Connections {
        target: UPower
        enabled: Prefs.autoBattery
        function onOnBatteryChanged() {
            root.setPerfMode(UPower.onBattery ? "powersave" : "balanced");
        }
    }

    // Turning Auto on applies the matching profile right away.
    Connections {
        target: Prefs
        function onAutoBatteryChanged() {
            if (Prefs.autoBattery) root.setPerfMode(UPower.onBattery ? "powersave" : "balanced");
        }
    }

    Process {
        id: query
        command: ["sh", "-c",
            "echo \"PROFILE:$(powerprofilesctl get 2>/dev/null)\";"
            + "echo \"MODE:$(makoctl mode 2>/dev/null | tr '\\n' ' ')\";"
            + "echo \"NIGHT:$(pgrep -x hyprsunset >/dev/null && echo 1 || echo 0)\";"
            + "echo \"BRIGHT:$(brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%')\";"
            + "echo \"WALL:$(awww query 2>/dev/null | head -n1 | sed -n 's/.*image: //p')\""]
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    // Toggles

    function cycleProfile() {
        if (profile === "") return;
        profileProc.running = true;
    }

    // A Process (not detached) so the new profile is read after the switch is done.
    Process {
        id: profileProc
        command: ["bash", root.scripts + "power-profile.sh", "toggle"]
        onExited: query.running = true
    }

    function toggleDnd() {
        dnd = !dnd;
        Quickshell.execDetached(["makoctl", "mode", "-t", "do-not-disturb"]);
    }

    function toggleNight() {
        night = !night;
        Quickshell.execDetached(["bash", scripts + "sunset-toggle.sh"]);
    }

    // Brightness: while the slider is dragged, only the last value is applied
    // (max ~12x/second), so we don't spawn a process on every mouse movement.
    property int _pendingBright: -1

    function setBrightness(p) {
        brightness = p;
        _pendingBright = p;
        if (!brightTimer.running) brightTimer.start();
    }

    Timer {
        id: brightTimer
        interval: 80
        onTriggered: Quickshell.execDetached(["brightnessctl", "-q", "set", root._pendingBright + "%"])
    }

    // The script decides on/off from the Wi-Fi radio state and sends a notification.
    // The UI follows through nmcli monitor and BlueZ events.
    function toggleAirplane() {
        Quickshell.execDetached(["bash", scripts + "airplane-toggle.sh"]);
    }

    function randomWallpaper() {
        // Sets the wallpaper (awww) and regenerates the shell colours.
        Quickshell.execDetached(["sh", scripts + "wallpaper.sh", "random"]);
        wallTimer.restart();
    }

    function setWallpaper(path) {
        wallpaper = path;
        Quickshell.execDetached(["sh", scripts + "wallpaper.sh", "set", path]);
        wallTimer.restart();
    }

    // Re-read the wallpaper name after the transition finishes.
    Timer {
        id: wallTimer
        interval: 2000
        onTriggered: query.running = true
    }

    // Unified screenshot overlay (modules/screenshot). mode: region | window | fullscreen.
    function screenshot(mode) {
        ShotState.begin(mode || "region");
    }

    // Power

    function lock() { LockState.lock(); }
    function logout() { Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"]); }
    function reboot() { Quickshell.execDetached(["systemctl", "reboot"]); }
    function poweroff() { Quickshell.execDetached(["systemctl", "poweroff"]); }
}
