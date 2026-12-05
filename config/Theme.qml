pragma Singleton

import QtQuick
import Quickshell
import qs.services

// Colors come from services/ShellPalette.qml Change them here, not in the modules.
// "Classic" material in the Impasto style: solid black, white text, blue accent.
Singleton {
    id: root

    // Interface scale (Settings > Appearance).
    // Every size in the shell is written in LOGICAL pixels. Each window draws its
    // content as a whole at this scale (Bar, Island and Settings wrap it in an
    // Item with scale: Theme.uiScale), so hand-written numbers (fonts, paddings,
    // card sizes) follow too. Use px() only for a size in SCREEN pixels, such as a
    // window's own size or margin; inside a window never multiply by hand.
    readonly property real uiMin: 0.75
    readonly property real uiMax: 1.5
    readonly property real uiScale: Math.max(uiMin, Math.min(uiMax, Prefs.uiScale))
    function px(n) { return Math.round(n * uiScale); }
    // For positions/sizes INSIDE a scaled window: rounds a logical value so it
    // lands on a whole device pixel after the window's scale (no blurry edges,
    // no 1px gaps between a zone and the notch).
    function snap(n) { return Math.round(n * uiScale) / uiScale; }
    // Same, but never smaller than n: for the size of a container, so its
    // content can't be clipped by a rounding step.
    function snapUp(n) { return Math.ceil(n * uiScale - 0.001) / uiScale; }

    // Colors
    // Everything below comes from services/Palette.qml: a preset, or the
    // wallpaper's colours (Settings > Appearance). They change live, with a
    // short fade, so a wallpaper switch repaints the whole shell.
    // Resolved here (not via a stored Palette property) so it can never be
    // undefined while the singletons are still being created.
    readonly property var pal: ShellPalette.resolve(Prefs.themeMode) ?? ShellPalette.build(ShellPalette.presets.classic)
    readonly property int paletteFade: lowPower ? 0 : 260

    property color bg: pal.bg
    property color surface: pal.surface
    property color surfaceHi: pal.surfaceHi
    property color border: pal.border
    property color text: pal.text
    property color textDim: pal.textDim
    property color textMuted: pal.textMuted
    property color accent: pal.accent
    property color accentSoft: pal.accentSoft   // slider fill, active tile border
    property color accentBg: pal.accentBg       // active tile background
    property color accentText: pal.accentText
    property color card: pal.card
    property color inkOnAccent: pal.inkOnAccent  // ink on an accent fill (not "onAccent": QML reads on+Capital as a signal handler)

    Behavior on bg        { ColorAnimation { duration: root.paletteFade } }
    Behavior on surface   { ColorAnimation { duration: root.paletteFade } }
    Behavior on surfaceHi { ColorAnimation { duration: root.paletteFade } }
    Behavior on border    { ColorAnimation { duration: root.paletteFade } }
    Behavior on text      { ColorAnimation { duration: root.paletteFade } }
    Behavior on textDim   { ColorAnimation { duration: root.paletteFade } }
    Behavior on accent    { ColorAnimation { duration: root.paletteFade } }
    Behavior on accentSoft { ColorAnimation { duration: root.paletteFade } }
    Behavior on accentBg  { ColorAnimation { duration: root.paletteFade } }
    Behavior on accentText { ColorAnimation { duration: root.paletteFade } }
    Behavior on card      { ColorAnimation { duration: root.paletteFade } }

    // Status colours stay fixed: a wallpaper must not change what "low battery" means.
    readonly property color good: "#3ecf6e"
    readonly property color warn: "#f0b44c"
    readonly property color bad: "#ef5a5a"

    // Ground of the bar and island: solid (classic) or see-through (glass)
    readonly property bool glass: Prefs.ground === "glass"
    readonly property color ground: glass ? Qt.rgba(bg.r, bg.g, bg.b, 0.75) : bg
    readonly property color groundSurface: glass ? Qt.rgba(surface.r, surface.g, surface.b, 0.65) : surface

    // Fonts (FiraCode Nerd Font is already installed, waybar uses it)
    readonly property string font: "FiraCode Nerd Font"
    readonly property int fontSize: 12
    readonly property int iconSize: 15

    // Sizes
    readonly property int barHeight: 34
    readonly property int barMargin: 8
    readonly property int radius: 12
    readonly property int pillRadius: 9
    readonly property int islandRadius: 22
    readonly property int notchFlare: 10     // inverted top corners of the notch
    readonly property int notchRadius: 14    // bottom corners of the notch at rest
    readonly property int pillPadding: 10
    readonly property int spacing: 6
    readonly property int pillPadY: 3        // min. vertical padding inside a Pill
    readonly property int zoneGap: 6         // gap between a bar zone and its neighbour
    readonly property int notchPad: 8        // notch body extends this far past the clock
    readonly property int capHeight: barHeight - 8   // every bar capsule (left, clock, right) is this tall at least

    // Widest a bar label may grow (LOGICAL px: the bar's scaler multiplies them by
    // uiScale, so a 150 here is 150 x uiScale on screen).
    readonly property int musicMaxWidth: 150
    readonly property int titleMaxWidth: 220
    readonly property int labelMaxWidth: 110

    // Shared layout of island faces and settings pages (logical px).
    readonly property int cardPadX: 18       // island card: side padding around a face
    readonly property int cardPadTop: 17
    readonly property int cardPadBottom: 17
    readonly property int cardRadius: 16     // cards inside a face / settings group
    readonly property int controlHeight: 30  // Button
    readonly property int controlSize: 28    // header icon buttons
    readonly property int headerHeight: 34   // IslandHeader / dashboard header
    readonly property int sectionGap: 12     // vertical gap between blocks
    readonly property int rowHeight: 60      // one row of a settings group
    readonly property int settingsWidth: 720
    readonly property int settingsHeight: 500
    readonly property int fontTitle: 18
    readonly property int fontSection: 14
    readonly property int fontSmall: 11

    // Animation (off in battery mode)
    readonly property bool lowPower: Prefs.perfMode === "powersave"
    readonly property int animFast: lowPower ? 0 : 160
    readonly property int animNormal: lowPower ? 0 : 240
    readonly property int animIsland: lowPower ? 0 : 320

    // Springs for the island morph (pocket-dots idea): the width pulls hard and
    // arrives first, the height is slack and lands after, so the notch OPENS
    // (widens, then drops) instead of inflating like a box. A spring keeps its
    // velocity, so peek -> dashboard mid-animation continues instead of restarting.
    readonly property real springW: 4.2
    readonly property real dampW: 0.34
    readonly property real springH: 3.0
    readonly property real dampH: 0.26
}
