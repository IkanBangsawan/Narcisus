pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Active media player via MPRIS (D-Bus, event-driven).
// Prefers whatever is playing; otherwise the first player.
Singleton {
    readonly property var players: Mpris.players.values
    readonly property MprisPlayer active: players.find(p => p.isPlaying) ?? players[0] ?? null

    function fmt(sec) {
        const s = Math.max(0, Math.floor(sec || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
}
