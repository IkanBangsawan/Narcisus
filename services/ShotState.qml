pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Screenshot session state (Ryoku-style unified overlay).
// The overlay (modules/screenshot/ShotOverlay.qml) sits in a LazyLoader in shell.qml
// and exists only while `active` is true, so a closed session costs 0 MB.
//
// begin(): grab ONE frozen frame of the focused monitor with grim (plus the window
// list from niri) BEFORE anything is drawn, then show the overlay on top of it.
// Region, Window and Fullscreen are just different selections on that frame, so
// switching between them is instant. Nothing polls and no timer runs while idle.
//
//   qs -p ~/Narcisus ipc call screenshot open | region | window | fullscreen
//
// An island that is open (dashboard, Camera page with its live webcam, an error
// notice, ...) STAYS OPEN and is part of the picture, so it can be captured. Only
// the island's own Screenshot button asks begin() to fold it first.
Singleton {
    id: root

    property bool busy: false     // grabbing the frozen frame
    property bool active: false   // overlay on screen
    property string mode: "region"
    property string output: ""
    property var windows: []      // visible windows of that output, logical px

    // In the runtime dir (tmpfs), outside ~/Narcisus so nothing triggers a live-reload.
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/narcisus-shot"
    // A new name every session: Qt caches pictures by URL, a reused name would
    // show the PREVIOUS screenshot.
    property string frozen: ""
    readonly property string script: Quickshell.shellPath("scripts/screenshot.sh")

    // mode: region | window | fullscreen. Calling it again while the overlay is up closes it.
    // closeIsland: true only when the call comes FROM the island (its Screenshot
    // button): the island would be in the way of what you wanted to shoot. A
    // keybind / IPC call leaves it open so you can capture it.
    function begin(m, closeIsland) {
        if (active) { end(); return; }
        if (busy) return;

        const ws = Niri.workspaces.find(w => w.is_focused);
        output = ws?.output ?? Quickshell.screens[0].name;
        mode = m || "region";
        frozen = dir + "/frozen-" + Date.now() + ".png";
        busy = true;

        // From the island's own button: let it fold first (0.6 s) so it is not in the picture.
        let wait = 0;
        if (closeIsland === true && IslandState.islandOpen) {
            IslandState.closeRequested();
            wait = 0.6;
        }

        grab.command = ["sh", "-c",
            "mkdir -p \"$1\" && sleep \"$2\" && grim -l 1 -o \"$3\" \"$4\" && niri msg -j windows || echo FAIL",
            "sh", dir, String(wait), output, frozen];
        grab.running = true;
    }

    // Path the overlay writes the cropped + annotated picture to.
    function newResult() {
        return dir + "/shot-" + Date.now() + ".png";
    }

    // Close the session (cancel, or after Copy / Save). The LazyLoader drops the overlay.
    function end() {
        active = false;
        busy = false;
        if (frozen !== "") Quickshell.execDetached(["rm", "-f", frozen]);
    }

    // The overlay cut and annotated the picture into `file`; screenshot.sh does the
    // rest (clipboard / file / satty, shutter sound, notification) and outlives the overlay.
    // action: copy | save | satty
    function finish(action, file) {
        Quickshell.execDetached(["bash", script, action, file]);
        end();
    }

    function fail(message) {
        Quickshell.execDetached(["notify-send", "-a", "Narcisus", "-i", "dialog-error", "Screenshot", message]);
        end();
    }

    // Topmost window under a point (logical px of the output), or null.
    function windowAt(x, y) {
        for (let i = windows.length - 1; i >= 0; i--) {
            const w = windows[i];
            if (x >= w.x && x < w.x + w.w && y >= w.y && y < w.y + w.h) return w;
        }
        return null;
    }

    function parseWindows(text) {
        let all;
        try { all = JSON.parse(text); } catch (e) { return []; }

        const ws = Niri.workspaces.find(w => w.output === output && w.is_active);
        const out = [];
        for (const w of all) {
            const l = w.layout;
            // No tile position = not on screen (another column, another workspace).
            if (!l || !l.tile_pos_in_workspace_view || !l.window_size) continue;
            if (ws && w.workspace_id !== ws.id) continue;
            const off = l.window_offset_in_tile ?? [0, 0];
            out.push({
                id: w.id,
                title: w.title ?? "",
                appId: w.app_id ?? "",
                floating: !!w.is_floating,
                focused: !!w.is_focused,   // Window mode preselects this one
                x: Math.round(l.tile_pos_in_workspace_view[0] + off[0]),
                y: Math.round(l.tile_pos_in_workspace_view[1] + off[1]),
                w: Math.round(l.window_size[0]),
                h: Math.round(l.window_size[1])
            });
        }
        // Floating windows sit above tiled ones.
        out.sort((a, b) => (a.floating ? 1 : 0) - (b.floating ? 1 : 0));
        return out;
    }

    Process {
        id: grab
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false;
                if (!text.trim().startsWith("[")) {
                    root.fail("Capture failed (is grim installed?)");
                    return;
                }
                root.windows = root.parseWindows(text);
                root.active = true;
            }
        }
    }
}
