import QtQuick
import Quickshell
import Quickshell.Io

// Feeds cliphist: `wl-paste --watch cliphist store`.
// Loaded by shell.qml through a LazyLoader, only while
// Settings > Launcher > Clipboard > "Keep a history" is on.
// Leave that off if niri already starts a cliphist watcher (spawn-at-startup),
// or every copy is stored twice.
// Entries kept / images apply the next time the watcher starts (toggle it).
Scope {
    Process {
        running: true
        command: ["wl-paste"]
            .concat(Prefs.clipboardImages ? [] : ["--type", "text"])
            .concat(["--watch", "cliphist", "-max-items", String(Prefs.clipboardKeep), "store"])
        // The compositor went away: let it go, don't loop.
    }
}
