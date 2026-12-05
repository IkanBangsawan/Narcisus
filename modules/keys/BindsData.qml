import QtQuick
import Quickshell
import Quickshell.Io

// niri has no IPC for its bind list, so it is read from the config files
// (Narcisus/niri/narcisus.kdl, plus any binds left in config.kdl).
// Read when the sheet/window is created, never watched. Read-only.
Item {
    id: root

    property var rows: []   // [{ group, action, mods: [], key }]

    readonly property var order: ["Shell", "Applications", "Windows", "Workspaces",
        "Session", "Utilities", "Media", "Screens", "Other"]

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/niri/config.kdl"
        blockLoading: true
    }

    FileView {
        id: own
        path: Quickshell.shellPath("niri/narcisus.kdl")
        blockLoading: true
    }

    Component.onCompleted: rows = fold(parse(own.text()).concat(parse(file.text())))
        .sort((a, b) => order.indexOf(a.group) - order.indexOf(b.group))

    // Drop // comments, but not slashes inside quotes.
    function strip(line) {
        let quoted = false;
        for (let i = 0; i < line.length; i++) {
            const c = line[i];
            if (c === "\\" && quoted) i++;
            else if (c === "\"") quoted = !quoted;
            else if (!quoted && c === "/" && line[i + 1] === "/") return line.slice(0, i);
        }
        return line;
    }

    function braces(s) {
        const t = s.replace(/"(\\.|[^"\\])*"/g, "");
        return t.split("{").length - t.split("}").length;
    }

    function keyName(k) {
        const names = {
            mod: "Super", super: "Super", ctrl: "Ctrl", control: "Ctrl", alt: "Alt", shift: "Shift",
            return: "Enter", slash: "/", comma: ",", period: ".", semicolon: ";",
            bracketleft: "[", bracketright: "]", page_up: "Page Up", page_down: "Page Down"
        };
        const n = names[k.toLowerCase()];
        if (n) return n;
        if (k.length === 1) return k.toUpperCase();
        return k.replace(/^XF86/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
    }

    function groupOf(action) {
        const a = action.toLowerCase();
        if (/narcisus|overview|hotkey|shortcuts-inhibit/.test(a)) return "Shell";
        if (/volume|brightness|playerctl|audio/.test(a)) return "Media";
        if (/lock-session|^quit|power-off|suspend/.test(a)) return "Session";
        if (/screenshot|wallpaper|walls/.test(a)) return "Utilities";
        if (/monitor/.test(a)) return "Screens";
        if (/workspace/.test(a)) return "Workspaces";
        if (/^spawn/.test(a)) return "Applications";
        if (/column|window|floating|tiling/.test(a)) return "Windows";
        return "Other";
    }

    function describe(action) {
        let s = action.replace(/"/g, "").replace(/^spawn(-sh)? /, "Run ").replace(/-/g, " ");
        if (action.startsWith("spawn")) s = action.replace(/^spawn(-sh)? /, "Run ").replace(/"/g, "");
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    function parse(text) {
        const found = [];
        let inside = false, buf = "";

        for (const raw of text.split("\n")) {
            const line = strip(raw).trim();
            if (!inside) {
                if (/^binds\s*\{/.test(line)) inside = true;
                continue;
            }
            if (line === "" || line.startsWith("/-")) continue;
            if (buf === "" && line === "}") break;

            buf += (buf ? " " : "") + line;
            if (buf.indexOf("{") < 0 || braces(buf) > 0) continue;

            const open = buf.replace(/"(\\.|[^"\\])*"/g, m => "_".repeat(m.length)).indexOf("{");
            const head = buf.slice(0, open).trim();
            const action = buf.slice(open + 1, buf.lastIndexOf("}")).trim().replace(/;$/, "");
            buf = "";

            const parts = head.split(/\s+/)[0].split("+");
            const title = head.match(/hotkey-overlay-title="([^"]*)"/);
            const label = title ? title[1] : describe(action);

            found.push({
                group: groupOf(action),
                action: label.charAt(0).toUpperCase() + label.slice(1),
                mods: parts.slice(0, -1).map(keyName),
                key: keyName(parts[parts.length - 1])
            });
        }
        return found;
    }

    // Workspace number keys become one row: "Focus workspace" 1…9.
    function fold(list) {
        const out = [], seen = {};
        for (const r of list) {
            if (!/^[0-9]$/.test(r.key)) { out.push(r); continue; }
            const action = r.action.replace(/ [0-9]+$/, "");
            const id = r.mods.join("+") + "|" + action;
            if (seen[id]) {
                seen[id].key = seen[id].first + "…" + r.key;
            } else {
                seen[id] = { group: r.group, action: action, mods: r.mods, key: r.key, first: r.key };
                out.push(seen[id]);
            }
        }
        return out;
    }

    // Every typed word must begin a word of the action, group or keys.
    function filter(query) {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        return rows.filter(r => {
            const hay = (r.action + " " + r.group + " " + r.mods.join(" ") + " " + r.key)
                .toLowerCase().split(/\s+/);
            return words.every(w => hay.some(h => h.startsWith(w)));
        });
    }
}
