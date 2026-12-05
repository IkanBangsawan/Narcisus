pragma Singleton

import QtQuick
import Quickshell

// Whether the session lock should exist. shell.qml builds modules/lock only
// while this is true.
Singleton {
    id: root

    property bool active: false

    function lock() {
        if (active) return;
        // A config reload while locked would destroy the lock without unlocking
        // it (niri then stays locked), so stop watching files until unlocked.
        Quickshell.watchFiles = false;
        IslandState.closeRequested();
        active = true;
    }

    // Only called by LockScreen after the Wayland lock has been given up.
    function release() {
        active = false;
        Quickshell.watchFiles = true;
    }
}
