pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Greeting scenes: where the files live and how the built-in ones get drawn.
//   built-in : lava | critters | koi | invaders, drawn by scripts/greeting.py
//              into ~/.config/narcisus/greeting/ (needs python3 + ImageMagick)
//   random   : cycles through the built-in ones
//   own gifs : any .gif in ~/.config/narcisus/gifs/, stored in Prefs as "gif:<file name>"
// The choice is Prefs.greetingScene. This singleton holds no model of the gifs
// folder: the settings page scans it only while it is open (FolderListModel).
Singleton {
    id: root

    readonly property string sceneDir: IslandState.dataDir + "/greeting"
    readonly property string gifDir: IslandState.dataDir + "/gifs"

    readonly property var scenes: [
        { id: "lava",     label: "Lava lamp" },
        { id: "critters", label: "Critters" },
        { id: "koi",      label: "Koi" },
        { id: "invaders", label: "Invaders" },
        { id: "random",   label: "Random" }
    ]
    readonly property var pool: ["lava", "critters", "koi", "invaders"]

    // Folders exist (draw makes them before anything else) once this is true.
    property bool ready: false
    // The last draw failed (python3 or ImageMagick missing).
    property bool failed: false
    // Bumped after each draw so images reload the new files.
    property int stamp: 0
    readonly property bool drawing: proc.running

    function sceneUrl(id) {
        return "file://" + sceneDir + "/greeting-" + id + ".gif?" + stamp;
    }

    // Percent-encoded per path segment, so names with spaces or # still load.
    function gifUrl(name) {
        return "file://" + gifDir + "/" + encodeURIComponent(name);
    }

    // Makes the folders and draws whatever scene is missing. Runs once per
    // session (again only after a failure, e.g. once ImageMagick is installed).
    function ensure() {
        if (proc.running || (ready && !failed)) return;
        proc.running = true;
    }

    Process {
        id: proc
        command: ["python3", Quickshell.shellPath("scripts/greeting.py"), "draw"]
        onExited: code => {
            root.failed = code !== 0;
            root.ready = true;
            root.stamp++;
        }
    }
}
