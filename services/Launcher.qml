pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Launcher logic (the face itself is modules/island/Launcher.qml).
//
// The first character picks the mode: plain text searches applications, a sigil
// switches to calculator (=), desk (>), windows (') or clipboard (;). The
// sigils are changeable in Settings > Launcher > Sigils.
//
// Patterns from impasto's LauncherService:
//   · frecency: launch count with exponential decay (half-life 30 days),
//     stored in ~/.config/narcisus/launcher-history.json, written on launch only
//   · kept apps get a bonus of one launch, so they lead until something else
//     is used more; Alphabetical ignores all of it
//   · the query lives here, because the island is sized from the results
//
// Memory: the desktop-entry index (Quickshell's DesktopEntries) and the history
// are created the first time the launcher or its settings page is touched.
// Nothing runs in the background; the clipboard is read with a one-shot
// `cliphist list` only while the clipboard mode is on screen.
Singleton {
    id: root

    property string query: ""

    // ── modes and sigils ──
    readonly property var defaultSigils: ({ calculate: "=", desk: ">", windows: "'", clipboard: ";" })

    function sigilOf(id) {
        const s = Prefs.launcherSigils;
        const v = s ? s[id] : undefined;
        return typeof v === "string" && v !== "" ? v : defaultSigils[id];
    }

    function setSigil(id, ch) {
        const next = Object.assign({}, Prefs.launcherSigils || {});
        next[id] = ch;
        Prefs.launcherSigils = next;
    }

    // The prefix-less mode must be last.
    readonly property var modes: [
        { id: "calculate", prefix: sigilOf("calculate"), label: "Calculate", icon: "\uf1ec",
          hint: "Work something out", empty: "An expression: 12 * 34, (5 + 5) / 2" },
        { id: "desk", prefix: sigilOf("desk"), label: "Desk", icon: "\uf085",
          hint: "Open a panel or an action", empty: "Nothing on the desk by that name" },
        { id: "windows", prefix: sigilOf("windows"), label: "Windows", icon: "\uf2d0",
          hint: "Find an open window", empty: "No window by that name is open" },
        { id: "clipboard", prefix: sigilOf("clipboard"), label: "Clipboard", icon: "\uf0ea",
          hint: "Copy something again",
          empty: clipMissing ? "cliphist is not installed or not working"
              : clipEntries.length === 0 ? "Nothing in the history yet (Settings > Launcher > Clipboard)"
              : "Nothing copied says that" },
        { id: "apps", prefix: "", label: "Apps", icon: "\uf002",
          hint: "Search applications", empty: "No application matches" }
    ]

    function modeFor(q) {
        const raw = q ?? "";
        for (let i = 0; i < modes.length; i++) {
            const m = modes[i];
            if (m.prefix !== "" && raw.startsWith(m.prefix)) return m;
        }
        return modes[modes.length - 1];
    }

    function termFor(q) {
        return (q ?? "").slice(modeFor(q).prefix.length).trim();
    }

    // Letters, digits and spaces start an app search, so they can't be sigils;
    // neither can a character another mode already uses.
    function accepts(modeId, ch) {
        if (ch.length !== 1 || /[A-Za-z0-9 ]/.test(ch)) return false;
        return !modes.some(m => m.id !== modeId && m.prefix === ch);
    }

    readonly property var results: search(query)

    // ── applications ──
    readonly property var apps: {
        const out = [];
        const list = DesktopEntries.applications.values;
        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (e.noDisplay) continue;
            out.push({
                kind: "app", id: e.id, name: e.name,
                subtitle: e.genericName || e.comment || "",
                icon: e.icon,
                keywords: Array.from(e.keywords ?? []).join(" ").toLowerCase(),
                entry: e
            });
        }
        return out;
    }

    function appById(id) {
        return apps.find(a => a.id === id) ?? null;
    }

    function launchApp(e) {
        if (!e) return;
        if (e.runInTerminal) Quickshell.execDetached(["kitty"].concat(Array.from(e.command)));
        else e.execute();
    }

    // ── launch history (frecency) ──
    readonly property real halfLife: 30 * 24 * 3600 * 1000

    // Mirrors the adapter: reading a JsonAdapter back in the turn it was
    // written returns the old value.
    property var launches: ({})

    FileView {
        path: Quickshell.env("HOME") + "/.config/narcisus/launcher-history.json"
        blockLoading: true
        watchChanges: false
        printErrors: false   // the file doesn't exist until the first launch
        onAdapterUpdated: writeAdapter()
        onLoaded: root.launches = history.launches ?? ({})

        JsonAdapter {
            id: history
            // desktop id -> { count, last }; decay is applied on read.
            property var launches: ({})
        }
    }

    function scoreOf(id) {
        const row = launches[id];
        if (!row || !row.count) return 0;
        return row.count * Math.pow(0.5, (Date.now() - (row.last ?? 0)) / halfLife);
    }

    function record(id) {
        if (!id) return;
        const next = Object.assign({}, launches);
        next[id] = { count: scoreOf(id) + 1, last: Date.now() };
        launches = next;
        history.launches = next;
    }

    // ── kept applications ──
    readonly property var kept: Prefs.launcherKept ?? []

    function isKept(id) { return kept.indexOf(id) >= 0; }

    function addKept(id) {
        if (id && !isKept(id)) Prefs.launcherKept = kept.concat([id]);
    }

    function removeKept(id) {
        Prefs.launcherKept = kept.filter(k => k !== id);
    }

    function toggleKept(id) {
        if (isKept(id)) removeKept(id);
        else addKept(id);
    }

    function moveKept(id, delta) {
        const a = kept.slice(), i = a.indexOf(id), j = i + delta;
        if (i < 0 || j < 0 || j >= a.length) return;
        a[i] = a[j];
        a[j] = id;
        Prefs.launcherKept = a;
    }

    function weightOf(app) {
        return scoreOf(app.id) + (isKept(app.id) ? 1 : 0);
    }

    // Sorted by:
    //   1. name starts with the term
    //   2. (By use) decayed launches + kept bonus, then the kept order
    //   3. name, accents and case aside
    // Alphabetical: only 1 and 3.
    function rank(term) {
        const found = [];
        for (const app of apps) {
            if (term !== "" && !app.name.toLowerCase().includes(term) && !app.keywords.includes(term))
                continue;
            found.push(app);
        }
        const byUse = Prefs.launcherOrder !== "alpha";
        found.sort((a, b) => {
            if (term !== "") {
                const la = a.name.toLowerCase().startsWith(term) ? 0 : 1;
                const lb = b.name.toLowerCase().startsWith(term) ? 0 : 1;
                if (la !== lb) return la - lb;
            }
            if (byUse) {
                const w = weightOf(b) - weightOf(a);
                if (Math.abs(w) > 0.0001) return w;
                const ka = kept.indexOf(a.id), kb = kept.indexOf(b.id);
                if (ka >= 0 && kb >= 0 && ka !== kb) return ka - kb;
            }
            return a.name.localeCompare(b.name, undefined, { sensitivity: "base" });
        });
        return found;
    }

    // ── search ──
    function search(q) {
        const mode = modeFor(q);
        const raw = termFor(q);
        const term = raw.toLowerCase();
        switch (mode.id) {
        case "calculate": return calculate(raw);
        case "desk": return desk(term);
        case "windows": return windows(term);
        case "clipboard": return clipboard(term);
        }
        // A sum typed without the prefix: needs a digit and an operator, so a
        // bare number or a name is never taken for one.
        const sum = /\d/.test(raw) && /[+\-*/%]/.test(raw) ? calculate(raw) : [];
        return sum.concat(rank(term)).concat(fallbacks(raw));
    }

    // ── calculator ──
    readonly property var arithmetic: /^[0-9+\-*/(). %]+$/

    function calculate(expr) {
        if (expr === "" || !arithmetic.test(expr)) return [];
        let v = null;
        try {
            v = Function("\"use strict\"; return (" + expr + ")")();
        } catch (e) { return []; }
        if (typeof v !== "number" || !Number.isFinite(v)) return [];
        v = Math.round(v * 1e10) / 1e10;
        return [{ kind: "calculation", id: "", icon: "\uf1ec", name: "" + v,
                  subtitle: expr + "  ·  Enter copies it" }];
    }

    // ── fallbacks under the apps ──
    readonly property string defaultSearchUrl: "https://duckduckgo.com/?q="
    readonly property var addressPattern: /^(https?:\/\/)?[\w-]+(\.[\w-]+)+(:\d+)?(\/\S*)?$/

    function fallbacks(text) {
        const q = text.trim();
        if (q === "") return [];
        const url = Prefs.launcherSearchUrl || defaultSearchUrl;
        const host = (url.match(/^https?:\/\/([^\/?#]+)/) ?? [])[1] ?? "";
        const rows = [];
        if (addressPattern.test(q))
            rows.push({ kind: "command", id: "open", icon: "\uf08e", name: "Open " + q,
                        subtitle: "In the browser",
                        argv: ["xdg-open", /^https?:\/\//.test(q) ? q : "https://" + q] });
        rows.push({ kind: "command", id: "web", icon: "\uf0ac", name: "Search the web for \u201c" + q + "\u201d",
                    subtitle: host || "Web search", argv: ["xdg-open", url + encodeURIComponent(q)] });
        rows.push({ kind: "command", id: "run", icon: "\uf120", name: "Run " + q,
                    subtitle: "As a command, in the background", argv: ["sh", "-c", q] });
        // The command is an argument, never part of the script; --hold keeps
        // the window and its output once it ends.
        rows.push({ kind: "command", id: "terminal", icon: "\uf120", name: "Run " + q + " in a terminal",
                    subtitle: "Stays open at the end", argv: ["kitty", "--hold", "sh", "-c", q] });
        return rows;
    }

    // ── desk: Narcisus' own panels and actions ──
    readonly property var deskItems: [
        { id: "dashboard", name: "Control centre", subtitle: "Toggles, sliders, media, weather", icon: "\uf0e4", mode: "dashboard" },
        { id: "keys", name: "Key sheet", subtitle: "Every shortcut on one sheet", icon: "\uf11c", mode: "keys" },
        { id: "packages", name: "Packages", subtitle: "Updates and what is installed", icon: "\uf1b2", mode: "packages" },
        { id: "calendar", name: "Calendar", subtitle: "", icon: "\uf073", page: 0 },
        { id: "notes", name: "Notes", subtitle: "", icon: "\uf249", page: 1 },
        { id: "calc", name: "Calculator", subtitle: "", icon: "\uf1ec", page: 2 },
        { id: "games", name: "Games", subtitle: "", icon: "\uf11b", page: 3 },
        { id: "pet", name: "Pet", subtitle: "", icon: "\uf1b0", page: 4 },
        { id: "settings", name: "Settings", subtitle: "The whole shell, in a window", icon: "\uf013", settings: true },
        { id: "night", name: "Night light", subtitle: "Toggle", icon: "\uf186", action: "night" },
        { id: "silent", name: "Silent", subtitle: "Do not disturb, toggle", icon: "\uf1f6", action: "silent" },
        { id: "lock", name: "Lock", subtitle: "Lock the session", icon: "\uf023", action: "lock" }
    ]

    function desk(term) {
        const lead = [], rest = [];
        function offer(e) {
            if (term === "") { rest.push(e); return; }
            const n = e.name.toLowerCase();
            if (n.startsWith(term)) lead.push(e);
            else if (n.includes(term) || e.subtitle.toLowerCase().includes(term)) rest.push(e);
        }
        for (const d of deskItems)
            offer(Object.assign({ kind: "desk" }, d));
        for (const m of modes) {
            if (m.id === "desk" || m.prefix === "") continue;
            offer({ kind: "mode", id: m.id, icon: m.icon, name: m.label, subtitle: m.hint, sigil: m.prefix });
        }
        return lead.concat(rest);
    }

    // ── windows (niri) ──
    function windows(term) {
        const out = [];
        const all = Object.values(Niri.windows);
        for (const w of all) {
            const title = (w.title ?? "").toLowerCase();
            const app = (w.app_id ?? "").toLowerCase();
            if (term !== "" && !title.includes(term) && !app.includes(term)) continue;
            const ws = Niri.workspaces.find(x => x.id === w.workspace_id);
            out.push({ kind: "window", id: w.id, icon: "\uf2d0", name: w.title || w.app_id || "Window",
                       subtitle: (w.app_id ?? "") + (ws ? "  ·  workspace " + ws.idx : "") });
        }
        out.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));
        return out;
    }

    // ── clipboard (cliphist) ──
    // `cliphist list` is run once when the mode comes on screen: no watcher
    // here. What feeds cliphist is services/ClipWatcher.qml (opt-in) or
    // whatever the user already starts with niri.
    property var clipEntries: []
    property bool clipMissing: false

    function loadClipboard() {
        clipProc.running = true;
    }

    function parseClip(text) {
        const out = [];
        const lines = text.split("\n");
        for (let i = 0; i < lines.length && out.length < 300; i++) {
            const line = lines[i];
            const t = line.indexOf("\t");
            if (t <= 0) continue;
            const preview = line.slice(t + 1).trim();
            const img = /^\[\[ binary data (.*) \]\]$/.exec(preview);
            out.push({ id: line.slice(0, t), line: line, text: preview, image: !!img, info: img ? img[1] : "" });
        }
        clipEntries = out;
    }

    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clipMissing = false;
                root.parseClip(text);
            }
        }
        onExited: (code, status) => {
            if (code !== 0) root.clipMissing = true;
        }
    }

    function clipboard(term) {
        const out = [];
        for (const e of clipEntries) {
            if (term !== "" && !(e.image ? "image picture" : e.text.toLowerCase()).includes(term)) continue;
            out.push({ kind: "clip", id: e.id, line: e.line, icon: e.image ? "\uf03e" : "\uf0ea",
                       name: e.image ? "Image" : e.text, subtitle: e.image ? e.info : "" });
        }
        return out;
    }

    function copyClip(id) {
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", id]);
    }

    function forgetClip(entry) {
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "sh", entry.line]);
        clipEntries = clipEntries.filter(e => e.id !== entry.id);
    }

    function wipeClipboard() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        clipEntries = [];
    }

    function copyText(text) {
        Quickshell.execDetached(["wl-copy", "--", text]);
    }

    // ── activation ──
    // Returns true when the island should close afterwards. "mode" rows (switch
    // the field to a sigil) are handled by the face, which owns the field.
    function activate(e) {
        if (!e) return false;
        switch (e.kind) {
        case "app":
            // Recorded here, so launches from elsewhere don't count.
            record(e.id);
            launchApp(e.entry);
            return true;
        case "desk":
            if (e.mode) { IslandState.mode = e.mode; return false; }
            if (e.page !== undefined) { IslandState.openApp(e.page); return false; }
            if (e.settings) { Prefs.windowOpen = true; return true; }
            if (e.action === "night") SysState.toggleNight();
            else if (e.action === "silent") SysState.toggleDnd();
            else if (e.action === "lock") SysState.lock();
            return true;
        case "window":
            Niri.action("focus-window", "--id", String(e.id));
            return true;
        case "calculation":
            copyText(e.name);
            return true;
        case "clip":
            copyClip(e.id);
            return true;
        case "command":
            Quickshell.execDetached(e.argv);
            return true;
        }
        return false;
    }
}
