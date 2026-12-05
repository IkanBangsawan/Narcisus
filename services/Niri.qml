pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Workspace & window state from `niri msg --json event-stream`.
// A single process for the whole shell; it sleeps at 0% CPU until niri sends an event.
Singleton {
    id: root

    property var workspaces: []        // sorted by output, then idx
    property var windows: ({})         // id -> window
    property var focusedWindowId: null
    property var keyboardLayouts: []
    property int keyboardIndex: 0
    readonly property string keyboardLayout: keyboardLayouts[keyboardIndex] ?? ""

    readonly property var focusedWindow: focusedWindowId !== null
        ? (windows[focusedWindowId] ?? null) : null

    // workspace_id -> true if it has windows
    readonly property var occupied: {
        const s = {};
        for (const k in windows) s[windows[k].workspace_id] = true;
        return s;
    }

    function workspacesFor(output) {
        return workspaces.filter(w => w.output === output);
    }

    function focusWorkspace(ws) {
        // idx in niri is per-monitor, so focus the monitor first.
        Quickshell.execDetached(["sh", "-c",
            `niri msg action focus-monitor '${ws.output}'; niri msg action focus-workspace ${ws.idx}`]);
    }

    function action(...args) {
        Quickshell.execDetached(["niri", "msg", "action", ...args]);
    }

    function handle(line) {
        let ev;
        try { ev = JSON.parse(line); } catch (e) { return; }

        if (ev.WorkspacesChanged) {
            workspaces = ev.WorkspacesChanged.workspaces.slice().sort((a, b) =>
                a.output === b.output ? a.idx - b.idx : (a.output < b.output ? -1 : 1));
        } else if (ev.WorkspaceActivated) {
            const id = ev.WorkspaceActivated.id;
            const focused = ev.WorkspaceActivated.focused;
            const target = workspaces.find(w => w.id === id);
            if (!target) return;
            workspaces = workspaces.map(w => {
                const n = Object.assign({}, w);
                if (w.output === target.output) n.is_active = (w.id === id);
                if (focused) n.is_focused = (w.id === id);
                return n;
            });
        } else if (ev.WindowsChanged) {
            const m = {};
            for (const w of ev.WindowsChanged.windows) {
                m[w.id] = w;
                if (w.is_focused) focusedWindowId = w.id;
            }
            windows = m;
        } else if (ev.WindowOpenedOrChanged) {
            const w = ev.WindowOpenedOrChanged.window;
            const m = Object.assign({}, windows);
            m[w.id] = w;
            windows = m;
            if (w.is_focused) focusedWindowId = w.id;
        } else if (ev.WindowClosed) {
            const m = Object.assign({}, windows);
            delete m[ev.WindowClosed.id];
            windows = m;
            if (focusedWindowId === ev.WindowClosed.id) focusedWindowId = null;
        } else if (ev.KeyboardLayoutsChanged) {
            keyboardLayouts = ev.KeyboardLayoutsChanged.keyboard_layouts.names;
            keyboardIndex = ev.KeyboardLayoutsChanged.keyboard_layouts.current_idx;
        } else if (ev.KeyboardLayoutSwitched) {
            keyboardIndex = ev.KeyboardLayoutSwitched.idx;
        } else if (ev.WindowFocusChanged) {
            focusedWindowId = ev.WindowFocusChanged.id;
        }
    }

    Process {
        id: stream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: data => root.handle(data)
        }
        // If niri restarts, reconnect after 2 seconds (one-shot, not a loop).
        onExited: restart.start()
    }

    Timer {
        id: restart
        interval: 2000
        onTriggered: stream.running = true
    }
}
