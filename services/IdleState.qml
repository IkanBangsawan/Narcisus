pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sleep, lock and "keep awake".
//
// KEEP AWAKE (island: header button + Quick toggles tile, Settings > Sleep & Lock)
//   Not saved: it is off after a restart on purpose. While it is on, one
//   `systemd-inhibit --what=idle` process holds an idle inhibitor, and hypridle
//   (ignore_systemd_inhibit = false) waits: no dim, no lock, no screen off, no
//   sleep. Closing the lid still sleeps. The process reads its stdin through `cat`,
//   so if the shell dies the pipe closes, `cat` ends and the inhibitor is gone.
//   Prefs.keepAwakeMinutes turns it off by itself (0 = until you turn it off).
//   No polling: one one-shot timer, only while it is on.
//
// TIMERS (Settings > Sleep & Lock)
//   Dim / lock / screen off / sleep are hypridle listeners. Changing one rewrites
//   ~/.config/hypr/hypridle.conf from Prefs and restarts hypridle (after a short
//   pause, so dragging through the chips writes once). Nothing is written until
//   you change something here; the file install.sh ships has the same defaults.
//
//   qs -p ~/Narcisus ipc call idle toggle | on | off
Singleton {
    id: root

    // ── keep awake ──
    property bool keepAwake: false

    function fmtMinutes(m) {
        return m >= 60 && m % 60 === 0 ? (m / 60) + " h" : m + " min";
    }

    // "Until off" or "1 h": what the tile and the page say about the auto-off.
    readonly property string limitLabel: Prefs.keepAwakeMinutes > 0 ? fmtMinutes(Prefs.keepAwakeMinutes) : "Until off"

    function setKeepAwake(on) { keepAwake = !!on; }
    function toggleKeepAwake() { keepAwake = !keepAwake; }

    Process {
        id: inhibit
        running: root.keepAwake
        stdinEnabled: true
        command: ["systemd-inhibit", "--what=idle", "--who=Narcisus", "--why=Keep awake", "--mode=block", "cat"]
        // It could not start (no systemd-inhibit) or someone killed it: do not claim to be awake.
        onExited: if (root.keepAwake && !inhibit.running) root.keepAwake = false
    }

    Timer {
        interval: Math.max(1, Prefs.keepAwakeMinutes) * 60000
        running: root.keepAwake && Prefs.keepAwakeMinutes > 0
        onTriggered: root.keepAwake = false
    }

    // ── timers -> hypridle ──
    property string status: ""
    readonly property string confPath: Quickshell.env("HOME") + "/.config/hypr/hypridle.conf"

    function setTimer(key, seconds) {
        Prefs[key] = seconds;
        applyTimer.restart();
    }

    function setSkipAudio(on) {
        Prefs.idleSkipAudio = on;
        applyTimer.restart();
    }

    function resetTimers() {
        Prefs.idleDim = 30;
        Prefs.idleLock = 60;
        Prefs.idleScreenOff = 300;
        Prefs.idleSleep = 900;
        Prefs.idleSkipAudio = true;
        applyTimer.restart();
    }

    Timer {
        id: applyTimer
        interval: 700
        onTriggered: root.apply()
    }

    // With "wait while audio plays", every action first checks for playback.
    function guard() {
        return Prefs.idleSkipAudio
            ? 'wpctl status | grep -q "active" || [ "$(playerctl status 2>/dev/null)" = "Playing" ] || '
            : "";
    }

    function listener(label, seconds, cmd, resume) {
        if (seconds <= 0) return "";
        return "# " + label + "\n"
            + "listener {\n"
            + "    timeout = " + seconds + "\n"
            + "    on-timeout = " + guard() + cmd + "\n"
            + (resume ? "    on-resume = " + resume + "\n" : "")
            + "}\n\n";
    }

    function config() {
        return "# Written by Narcisus (Settings > Sleep & Lock). Change the timers there:\n"
            + "# this file is rewritten when you do. Start it from niri: spawn-at-startup \"hypridle\"\n\n"
            + "general {\n"
            + "    # Narcisus lock screen; hyprlock only if the Narcisus shell is not running.\n"
            + "    lock_cmd = qs -p $HOME/Narcisus ipc call lock lock || pidof hyprlock || hyprlock\n"
            + "    before_sleep_cmd = loginctl lock-session\n"
            + "    after_sleep_cmd = niri msg action power-on-monitors\n"
            + "    ignore_dbus_inhibit = false\n"
            + "    ignore_systemd_inhibit = false\n"
            + "}\n\n"
            + listener("Dim the screen", Prefs.idleDim, "brightnessctl -s set 15%", "brightnessctl -r")
            + listener("Lock", Prefs.idleLock, "loginctl lock-session", "")
            + listener("Screen off", Prefs.idleScreenOff, "niri msg action power-off-monitors", "niri msg action power-on-monitors")
            + listener("Sleep (suspend)", Prefs.idleSleep, "systemctl suspend", "");
    }

    function apply() {
        if (writer.running) {
            applyTimer.restart();
            return;
        }
        status = "Saving…";
        // The text is passed as an argument, so nothing in it is ever expanded by sh.
        writer.command = ["sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\" || exit 1; "
            + "command -v hypridle >/dev/null 2>&1 || exit 3; "
            + "pkill -x hypridle; sleep 0.4; setsid -f hypridle >/dev/null 2>&1 </dev/null; exit 0",
            "sh", confPath, config()];
        writer.running = true;
    }

    Process {
        id: writer
        onExited: code => {
            root.status = code === 0 ? "Saved to ~/.config/hypr/hypridle.conf, hypridle restarted."
                : code === 3 ? "Saved, but hypridle is not installed (pacman -S hypridle)."
                : "Could not write ~/.config/hypr/hypridle.conf.";
        }
    }
}
