pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Colour palette of the shell: a static preset, or "adaptive" = taken from the
// wallpaper. scripts/palette.py writes ~/.config/narcisus/colors.json (matugen,
// wal or a built-in extractor); a FileView with watchChanges reloads it, so the
// shell repaints the moment it changes. No timers, no polling.
Singleton {
    id: root

    readonly property string stateDir: Quickshell.env("HOME") + "/.config/narcisus"
    readonly property string paletteScript: Quickshell.shellPath("scripts/palette.py")
    readonly property string wallScript: Quickshell.shellPath("scripts/wallpaper.sh")
    readonly property string wallDir: Quickshell.env("HOME") + "/.config/walls"

    readonly property bool adaptive: Prefs.themeMode === "adaptive"
    readonly property alias busy: genProc.running
    property bool failed: false
    property string source: ""        // backend that made colors.json
    property var dyn: null            // parsed colors.json
    property bool triedInit: false
    property var queue: null

    readonly property var order: [
        { id: "adaptive", name: "Adaptive (Wallpaper)" },
        { id: "classic",  name: "Classic" },
        { id: "mocha",    name: "Catppuccin Mocha" },
        { id: "latte",    name: "Catppuccin Latte" },
        { id: "tokyo",    name: "Tokyo Night" },
        { id: "gruvbox",  name: "Gruvbox" },
        { id: "nord",     name: "Nord" },
        { id: "rosepine", name: "Rosé Pine" }
    ]

    // Core tokens; the rest is derived in build(). Classic keeps the original
    // look, with its hand-picked extras.
    readonly property var presets: ({
        classic: { bg: "#0b0b0d", surface: "#16161a", surfaceHi: "#222228", border: "#1f1f25",
                   text: "#ecebe8", textDim: "#8c8b93", textMuted: "#3d3d45",
                   accent: "#2f6bf0", accentText: "#7aa2ff",
                   accentSoft: "#2b4a8f", accentBg: "#141d36", card: "#141418" },
        mocha:   { bg: "#11111b", surface: "#181825", surfaceHi: "#313244", border: "#2a2b3c",
                   text: "#cdd6f4", textDim: "#a6adc8", textMuted: "#585b70",
                   accent: "#89b4fa", accentText: "#b4befe" },
        latte:   { bg: "#eff1f5", surface: "#e6e9ef", surfaceHi: "#ccd0da", border: "#dce0e8",
                   text: "#4c4f69", textDim: "#6c6f85", textMuted: "#9ca0b0",
                   accent: "#1e66f5", accentText: "#1e66f5" },
        tokyo:   { bg: "#16161e", surface: "#1a1b26", surfaceHi: "#292e42", border: "#24283b",
                   text: "#c0caf5", textDim: "#a9b1d6", textMuted: "#565f89",
                   accent: "#7aa2f7", accentText: "#7dcfff" },
        gruvbox: { bg: "#1d2021", surface: "#282828", surfaceHi: "#3c3836", border: "#32302f",
                   text: "#ebdbb2", textDim: "#a89984", textMuted: "#665c54",
                   accent: "#d79921", accentText: "#fabd2f" },
        nord:    { bg: "#242933", surface: "#2e3440", surfaceHi: "#3b4252", border: "#343b49",
                   text: "#eceff4", textDim: "#d8dee9", textMuted: "#4c566a",
                   accent: "#88c0d0", accentText: "#8fbcbb" },
        rosepine:{ bg: "#191724", surface: "#1f1d2e", surfaceHi: "#26233a", border: "#2a2740",
                   text: "#e0def4", textDim: "#908caa", textMuted: "#524f67",
                   accent: "#c4a7e7", accentText: "#ebbcba" }
    })

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }

    function lum(c) {
        const f = x => x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    // Ink on top of an accent fill: near-black or white, whichever reads better.
    function inkOn(c) {
        return lum(c) > 0.35 ? Qt.color("#101014") : Qt.color("#ffffff");
    }

    function build(p) {
        const bg = Qt.color(p.bg), su = Qt.color(p.surface), ac = Qt.color(p.accent);
        return {
            bg: bg, surface: su,
            surfaceHi: Qt.color(p.surfaceHi), border: Qt.color(p.border),
            text: Qt.color(p.text), textDim: Qt.color(p.textDim), textMuted: Qt.color(p.textMuted),
            accent: ac, accentText: Qt.color(p.accentText),
            accentSoft: p.accentSoft ? Qt.color(p.accentSoft) : mix(bg, ac, 0.5),
            accentBg: p.accentBg ? Qt.color(p.accentBg) : mix(bg, ac, 0.16),
            card: p.card ? Qt.color(p.card) : mix(bg, su, 0.7),
            inkOnAccent: inkOn(ac)
        };
    }

    // Palette of a theme id (also used by the Settings swatches).
    function resolve(id) {
        try {
            if (id === "adaptive" && dyn) return build(dyn);
            return build(presets[id] ?? presets.classic);
        } catch (e) {
            return build(presets.classic);
        }
    }

    readonly property var current: resolve(Prefs.themeMode)

    function useTheme(id) {
        Prefs.themeMode = id;
        if (id === "adaptive") generate("");
    }

    // Make colors.json from IMAGE ("" = the wallpaper now on screen).
    function generate(image) {
        const args = ["python3", paletteScript, "generate"];
        if (image) args.push(image);
        if (genProc.running) { queue = args; return; }
        failed = false;
        genProc.command = args;
        genProc.running = true;
    }

    // Wallpaper + colours together (scripts/wallpaper.sh).
    function setWallpaper(path) {
        Quickshell.execDetached(["sh", wallScript, "set", path]);
    }
    function randomWallpaper() {
        Quickshell.execDetached(["sh", wallScript, "random"]);
    }

    function parse(text) {
        try {
            const j = JSON.parse(text);
            build(j);                 // throws if a token is missing
            source = j.source ?? "";
            dyn = j;
        } catch (e) {
            console.warn("Palette: bad colors.json:", e);
        }
    }

    Process {
        id: genProc
        onExited: code => {
            root.failed = code !== 0;
            view.reload();
            if (root.queue) {
                const a = root.queue;
                root.queue = null;
                Qt.callLater(() => { root.failed = false; genProc.command = a; genProc.running = true; });
            }
        }
    }

    FileView {
        id: view
        path: root.stateDir + "/colors.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parse(text())
        // First run in adaptive mode: no file yet, make it from the current wallpaper.
        onLoadFailed: {
            if (root.adaptive && !root.triedInit) {
                root.triedInit = true;
                root.generate("");
            }
        }
    }
}
