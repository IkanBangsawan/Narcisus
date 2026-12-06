pragma Singleton

import QtQuick
import Quickshell
import "DashGrid.js" as G

// The control centre (dashboard) as a grid of blocks.
//   · grid size  : Prefs.ccCols x Prefs.ccRows cells (Settings > Control Centre)
//   · placement  : Prefs.ccLayout, null = the default layout
//   · top row    : Prefs.topLeft / Prefs.topRight (header buttons)
// The grid maths is in DashGrid.js (pure functions, testable on their own).
// Pattern from impasto's ControlsService; one source for the dashboard,
// its arrange mode and the settings page.
Singleton {
    id: root

    // One cell = one quick-toggle tile. 6 x 8 reproduces the old fixed dashboard
    // (3 columns of 240 px, ~400 px tall).
    readonly property int cellW: 116
    readonly property int cellH: 44
    readonly property int gap: 8

    readonly property int cols: Prefs.ccCols
    readonly property int rows: Prefs.ccRows

    readonly property int minCols: 2
    readonly property int maxCols: 6
    readonly property int minRows: 2
    readonly property int maxRows: 8

    function span(n, cell) { return n * cell + Math.max(0, n - 1) * gap; }
    readonly property int gridW: span(cols, cellW)
    readonly property int gridH: span(rows, cellH)

    // ── blocks ──
    // w/h = default size; min/max = limits while resizing.
    readonly property var blocks: ({
        toggles:       { name: "Quick toggles", icon: "", w: 2, h: 3, minW: 1, minH: 1 },
        brightness:    { name: "Brightness",    icon: "", w: 2, h: 1, minW: 2, minH: 1, maxH: 1 },
        volume:        { name: "Volume",        icon: "", w: 2, h: 1, minW: 2, minH: 1, maxH: 1 },
        media:         { name: "Media",         icon: "", w: 2, h: 3, minW: 2, minH: 2 },
        weather:       { name: "Weather",       icon: "", w: 2, h: 3, minW: 2, minH: 2 },
        calendar:      { name: "Calendar",      icon: "", w: 2, h: 5, minW: 2, minH: 4 },
        appearance:    { name: "Wallpaper",     icon: "", w: 2, h: 3, minW: 2, minH: 2 },
        notifications: { name: "Notifications", icon: "", w: 2, h: 5, minW: 2, minH: 2 },
        greeting:      { name: "Greeting",      icon: "", w: 2, h: 3, minW: 2, minH: 2 }
    })
    readonly property var blockIds: Object.keys(blocks)

    readonly property var defaultLayout: [
        { id: "toggles",       x: 0, y: 0, w: 2, h: 3 },
        { id: "brightness",    x: 0, y: 3, w: 2, h: 1 },
        { id: "volume",        x: 0, y: 4, w: 2, h: 1 },
        { id: "media",         x: 0, y: 5, w: 2, h: 3 },
        { id: "weather",       x: 2, y: 0, w: 2, h: 3 },
        { id: "calendar",      x: 2, y: 3, w: 2, h: 5 },
        { id: "appearance",    x: 4, y: 0, w: 2, h: 3 },
        { id: "notifications", x: 4, y: 3, w: 2, h: 5 }
    ]

    // What the dashboard draws: the saved layout, re-seated in the current grid
    // (a hand-edited settings.json can't put a block outside it).
    readonly property var layout: G.fit(
        Prefs.ccLayout && Prefs.ccLayout.length !== undefined ? Prefs.ccLayout : defaultLayout,
        blocks, cols, rows)

    // Blocks not on the grid (shown in the arrange tray).
    readonly property var hidden: blockIds.filter(id => !layout.some(b => b.id === id))

    function save(l) { if (l) Prefs.ccLayout = l; return !!l; }

    function setCols(c) {
        c = Math.max(minCols, Math.min(maxCols, c));
        if (c === cols) return;
        const l = G.resizeGrid(layout, blocks, cols, c, rows);
        Prefs.ccCols = c;
        Prefs.ccLayout = l;
    }
    function setRows(r) {
        r = Math.max(minRows, Math.min(maxRows, r));
        if (r === rows) return;
        const l = G.fit(layout, blocks, cols, r);
        Prefs.ccRows = r;
        Prefs.ccLayout = l;
    }

    // Where a dragged block would really land (see DashGrid.drop): { layout, x, y } or null.
    function dropAt(id, x, y) { return G.drop(layout, id, x, y, cols, rows); }
    function move(id, x, y) {
        const d = dropAt(id, x, y);
        return d ? save(d.layout) : false;
    }
    function resize(id, w, h) { return save(G.resize(layout, blocks, id, w, h, cols, rows)); }
    function remove(id) { return save(G.remove(layout, id)); }
    function add(id, x, y) { return save(G.add(layout, blocks, id, cols, rows, x, y)); }

    // Would a block fit at (x, y, w, h)? Used for the drop preview.
    function canPlace(id, x, y, w, h) {
        const r = { id: id, x: x, y: y, w: w, h: h };
        return G.inside(r, cols, rows) && G.free(layout, r, id);
    }

    function restore() {
        Prefs.ccCols = 6;
        Prefs.ccRows = 8;
        Prefs.ccLayout = null;
    }

    // ── arrange mode ──
    // Not saved: true while the dashboard shows its grid for editing.
    property bool arranging: false

    // ── the top row (dashboard header) ──
    readonly property var buttons: ({
        keys:     { name: "Key sheet",   icon: "" },
        packages: { name: "Packages",    icon: "" },
        calendar: { name: "Calendar",    icon: "" },
        notes:    { name: "Notes",       icon: "" },
        calc:     { name: "Calculator",  icon: "" },
        games:    { name: "Games",       icon: "" },
        pet:      { name: "Pet",         icon: "" },
        camera:   { name: "Camera",      icon: "\uf030" },
        screenshot: { name: "Screenshot", icon: "" },
        night:    { name: "Night light", icon: "" },
        silent:   { name: "Silent",      icon: "" },
        awake:    { name: "Keep awake",  icon: "" },
        settings: { name: "Settings",    icon: "" },
        lock:     { name: "Lock",        icon: "" },
        logout:   { name: "Log out",     icon: "", confirm: true },
        reboot:   { name: "Restart",     icon: "", confirm: true },
        poweroff: { name: "Power off",   icon: "", confirm: true }
    })
    readonly property var buttonIds: Object.keys(buttons)
    readonly property var topLeft: (Prefs.topLeft || []).filter(id => buttons[id])
    readonly property var topRight: (Prefs.topRight || []).filter(id => buttons[id])
    readonly property var unusedButtons: buttonIds.filter(id => !topLeft.includes(id) && !topRight.includes(id))

    // side: "left" | "right" | "" (take it off the row)
    function placeButton(id, side, index) {
        const r = G.placeButton(topLeft, topRight, id, side, index);
        Prefs.topLeft = r.left;
        Prefs.topRight = r.right;
    }

    function restoreTopRow() {
        Prefs.topLeft = ["keys", "packages", "calendar", "notes", "calc", "games", "pet", "camera"];
        Prefs.topRight = ["awake", "settings", "lock", "logout", "reboot", "poweroff"];
    }
}
