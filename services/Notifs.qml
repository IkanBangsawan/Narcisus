pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Notification history from mako (makoctl), so mako stays the
// notification daemon (~5 MB). Read once when the dashboard opens.
Singleton {
    id: root

    property var items: []
    property int clearedId: 0

    function refresh() {
        proc.running = true;
    }

    // mako has no "clear history", so remember the last id and hide anything older.
    function clear() {
        clearedId = Math.max(clearedId, ...items.map(i => i.id));
        items = [];
    }

    function un(v) {
        return (v !== null && typeof v === "object" && "data" in v) ? v.data : v;
    }

    function parse(text) {
        let j;
        try { j = JSON.parse(text); } catch (e) { items = []; return; }

        // Old format: {"type":"aa{sv}","data":[[{...}]]}  /  New format (-j): [{...}]
        let arr = [];
        if (Array.isArray(j)) arr = j;
        else if (j && Array.isArray(j.data)) arr = Array.isArray(j.data[0]) ? j.data[0] : j.data;

        items = arr.map(n => ({
            id: Number(un(n.id) ?? 0),
            app: String(un(n["app-name"] ?? n.app_name ?? n.appName) ?? ""),
            summary: String(un(n.summary) ?? ""),
            body: String(un(n.body) ?? "")
        })).filter(n => n.id > clearedId).slice(0, 30);
    }

    Process {
        id: proc
        command: ["sh", "-c", "makoctl history -j 2>/dev/null || makoctl history"]
        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }
}
