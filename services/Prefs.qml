pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// User settings, saved to ~/.config/narcisus/settings.json.
// Written only when something changes (no timers).
Singleton {
    id: root

    // Not saved: true while the settings window is open.
    property bool windowOpen: false

    // Absolute path of the wallpaper (services/WallpaperState.qml).
    property alias wallpaperPath: saved.wallpaperPath

    property alias barStyle: saved.barStyle
    property alias barLeft: saved.barLeft
    property alias barRight: saved.barRight
    property alias islandShape: saved.islandShape   // floating | notch
    property alias ground: saved.ground             // classic | glass
    property alias themeMode: saved.themeMode       // adaptive | classic | mocha | latte | tokyo | gruvbox | nord | rosepine
    property alias sides: saved.sides               // capsules | wallpaper
    property alias wsStyle: saved.wsStyle           // dots | numbers
    property alias perfMode: saved.perfMode
    property alias autoBattery: saved.autoBattery
    property alias petStyle: saved.petStyle
    property alias uiScale: saved.uiScale           // interface scale, 0.75 - 1.5 (Theme.uiScale clamps it)
    property alias weatherPlace: saved.weatherPlace
    property alias weatherLat: saved.weatherLat
    property alias weatherLon: saved.weatherLon

    // Control centre (dashboard): grid size, block placement, header buttons.
    // Logic lives in services/DashLayout.qml.
    property alias ccCols: saved.ccCols
    property alias ccRows: saved.ccRows
    property alias ccLayout: saved.ccLayout       // null = default layout ([] = empty grid)
    property alias topLeft: saved.topLeft         // header buttons after the clock
    property alias topRight: saved.topRight       // header buttons before the battery

    // Launcher (services/Launcher.qml, modules/island/Launcher.qml).
    // Launch counts live apart, in ~/.config/narcisus/launcher-history.json.
    property alias launcherOrder: saved.launcherOrder         // use | alpha
    property alias launcherResults: saved.launcherResults     // rows shown, 4-14
    property alias launcherFits: saved.launcherFits           // true = as tall as the answer
    property alias launcherKept: saved.launcherKept           // kept apps (desktop ids), in order
    property alias launcherSigils: saved.launcherSigils       // { mode: character }
    property alias launcherSearchUrl: saved.launcherSearchUrl // web fallback, query appended
    property alias clipboardWatch: saved.clipboardWatch       // run wl-paste -> cliphist store
    property alias clipboardKeep: saved.clipboardKeep         // entries cliphist keeps
    property alias clipboardImages: saved.clipboardImages     // store pictures too

    // Equalizer (services/Eq.qml, modules/island/MediaEq.qml): 10 gains in dB (-12..12).
    property alias eqBands: saved.eqBands
    property alias eqPreset: saved.eqPreset   // flat | bass | treble | vocal | pop | rock | jazz | classic | custom

    // Camera (modules/island/Camera.qml). cameraDevice = "<description>#<n>" (n = nth device with that name).
    property alias cameraDevice: saved.cameraDevice
    property alias cameraMirror: saved.cameraMirror   // flip the preview left-right (like a call)
    property alias cameraFlip: saved.cameraFlip       // flip the preview upside-down
    // Last effect picked in the Camera page: natural | palette | mono | warm | pixel | glow | crt
    // (GPU, inside QML) or blur | stage | shades | crown | sparkle | ears | halo (AR, scripts/cam_fx.py).
    property alias cameraEffect: saved.cameraEffect

    // Sleep & Lock timers in seconds, 0 = off (services/IdleState.qml writes them into
    // ~/.config/hypr/hypridle.conf). Keep awake itself is NOT saved; keepAwakeMinutes is
    // its auto-off (0 = until turned off). awakeSeeded: the header button was added once.
    property alias idleDim: saved.idleDim
    property alias idleLock: saved.idleLock
    property alias idleScreenOff: saved.idleScreenOff
    property alias idleSleep: saved.idleSleep
    property alias idleSkipAudio: saved.idleSkipAudio
    property alias keepAwakeMinutes: saved.keepAwakeMinutes
    property alias awakeSeeded: saved.awakeSeeded

    // Face unlock on the lock screen (services/FaceUnlock.qml, modules/lock/). Needs howdy.
    property alias faceUnlock: saved.faceUnlock

    // Password mask on the lock screen (components/PasswordChars.qml):
    // caelestia | dots | shapes | pills
    property alias lockCharStyle: saved.lockCharStyle

    readonly property var lockCharStyles: [
        { id: "caelestia", name: "Caelestia Geometry", info: "Mixed shapes and little mascots" },
        { id: "dots",      name: "Classic Dots",       info: "Clean round dots" },
        { id: "shapes",    name: "Minimal Shapes",     info: "Symmetric geometry" },
        { id: "pills",     name: "Capsules",           info: "Small bars that bounce in" }
    ]

    // Greeting scene (services/Greeting.qml, dashboard block "greeting"):
    // lava | critters | koi | invaders | random | "gif:<file in ~/.config/narcisus/gifs/>"
    property alias greetingScene: saved.greetingScene

    readonly property var moduleNames: ({
        workspaces: "Workspaces", title: "Window title", tray: "Tray",
        network: "Network", volume: "Volume", battery: "Battery", music: "Music"
    })

    // The music pill replaces the window title: move old saved layouts over once.
    Component.onCompleted: {
        if (barLeft.includes("title")) barLeft = barLeft.map(m => m === "title" ? "music" : m);
        if (barRight.includes("title")) barRight = barRight.map(m => m === "title" ? "music" : m);

        // Keep awake: put its button on a saved dashboard header once. Take it off
        // in Settings > Control Centre and it stays off.
        if (!awakeSeeded) {
            awakeSeeded = true;
            if (!topLeft.includes("awake") && !topRight.includes("awake")) topRight = ["awake"].concat(topRight);
        }
    }

    readonly property var petStyles: ({
        creature: "Creature", plush: "Plush", paper: "Paper", pixel: "Pixel"
    })

    function resetBar() {
        barStyle = "classic";
        barLeft = ["workspaces", "music"];
        barRight = ["tray", "network", "volume", "battery"];
    }

    // zone: "left" | "right" | "hidden"
    function place(id, zone) {
        const l = barLeft.filter(m => m !== id);
        const r = barRight.filter(m => m !== id);
        if (zone === "left") l.push(id);
        else if (zone === "right") r.push(id);
        barLeft = l;
        barRight = r;
    }

    // Move a module one step inside its zone.
    function shift(id, delta) {
        const isLeft = barLeft.includes(id);
        const a = (isLeft ? barLeft : barRight).slice();
        const i = a.indexOf(id), j = i + delta;
        if (i < 0 || j < 0 || j >= a.length) return;
        a[i] = a[j];
        a[j] = id;
        if (isLeft) barLeft = a;
        else barRight = a;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/narcisus/settings.json"
        blockLoading: true
        watchChanges: false
        printErrors: false   // the file doesn't exist until the first change
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: saved
            property string wallpaperPath: ""
            property string barStyle: "classic"
            property string islandShape: "floating"
            property string ground: "classic"
            property string themeMode: "adaptive"
            property string sides: "capsules"
            property string wsStyle: "dots"
            property var barLeft: ["workspaces", "music"]
            property var barRight: ["tray", "network", "volume", "battery"]
            property string perfMode: "balanced"
            property bool autoBattery: false
            property string petStyle: "creature"
            property real uiScale: 1.0
            property string weatherPlace: "Palu"
            property real weatherLat: -0.8917
            property real weatherLon: 119.8707
            property int ccCols: 6
            property int ccRows: 8
            property var ccLayout: null
            property var topLeft: ["keys", "packages", "calendar", "notes", "calc", "games", "pet", "camera"]
            property var topRight: ["awake", "settings", "lock", "logout", "reboot", "poweroff"]
            property string launcherOrder: "use"
            property int launcherResults: 8
            property bool launcherFits: true
            property var launcherKept: []
            property var launcherSigils: ({ calculate: "=", desk: ">", windows: "'", clipboard: ";" })
            property string launcherSearchUrl: "https://duckduckgo.com/?q="
            property bool clipboardWatch: false
            property int clipboardKeep: 100
            property bool clipboardImages: true
            property var eqBands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
            property string eqPreset: "flat"
            property string greetingScene: "random"
            property string cameraDevice: ""
            property bool cameraMirror: true
            property bool cameraFlip: false
            property string cameraEffect: "natural"
            property int idleDim: 30
            property int idleLock: 60
            property int idleScreenOff: 300
            property int idleSleep: 900
            property bool idleSkipAudio: true
            property int keepAwakeMinutes: 0
            property bool awakeSeeded: false
            property bool faceUnlock: false
            property string lockCharStyle: "caelestia"
        }
    }
}
