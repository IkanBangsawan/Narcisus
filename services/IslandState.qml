pragma Singleton

import QtQuick
import Quickshell

// Small state that must survive the island closing/opening.
Singleton {
    // "peek" (first click) | "dashboard" (second click) | "app" (notes, games, ...)
    property string mode: "peek"

    // Last open app page.
    property int page: 0

    readonly property var pages: [
        { icon: "\uf073", name: "Calendar",   file: "Calendar.qml" },
        { icon: "\uf249", name: "Notes",      file: "Notes.qml" },
        { icon: "\uf1ec", name: "Calculator", file: "Calculator.qml" },
        { icon: "\uf11b", name: "Games",      file: "Tetris.qml" },
        { icon: "\uf1b0", name: "Pet",        file: "Pet.qml" },
        { icon: "\uf030", name: "Camera",     file: "Camera.qml" }
    ]

    function pageIndex(file) {
        return Math.max(0, pages.findIndex(p => p.file === file));
    }

    // true from the moment the island starts folding until it is gone again.
    // Camera.qml turns the webcam off on this, so the LED does not wait for the
    // fold animation.
    property bool closing: false

    // true while an island window exists on any monitor (set by Island.qml).
    // ShotState waits for it to fold before grabbing the frozen frame.
    property bool islandOpen: false

    // Opening from a keybind (see shell.qml).
    property string startMode: "peek"
    signal openRequest(string output, string mode)

    property int pkgTab: 0
    property bool keyWindowOpen: false

    // Monitor the Settings window is on ("" = closed). The click-away windows on
    // the OTHER monitors read it (modules/settings/AwayWindow.qml).
    property string settingsOutput: ""

    // Lets any page close the island (e.g. before opening an external window).
    signal closeRequested()

    // A face's back button (IslandHeader): the island steps back one level, as Esc does.
    signal backRequested()

    function openApp(i) {
        page = i;
        mode = "app";
    }

    // Storage for notes, pet, game scores. Outside ~/Narcisus so writing
    // data doesn't trigger a Quickshell config live-reload.
    readonly property string dataDir: Quickshell.env("HOME") + "/.config/narcisus"
}
