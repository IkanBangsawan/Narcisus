import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.components
import qs.services

// The island grows out of the clock pill / notch in the bar.
//   first click  -> Peek       (clock, weather, song, battery)
//   click peek   -> Dashboard  (toggles, sliders, media, weather, calendar, notifications)
//   app icons    -> AppView    (notes, calculator, games, pet)
// Loaded via LazyLoader in Bar.qml: when closed the whole QML tree is destroyed (0 MB).
// Inside, only ONE face is loaded at a time.
//
// Close: click outside the card. Esc steps BACK one level
// (app -> dashboard -> peek -> closed), so the 2-click dashboard also folds
// back in two steps. A face opened directly (IPC/keybind) closes on Esc.
//
// Motion (adapted from pocket-dots):
//   · width and height run on separate springs: the notch widens first and
//     drops after, so it unfolds instead of inflating like a box. Springs keep
//     velocity, so clicking peek while it is still opening continues smoothly.
//   · when the face changes the old one fades out BEFORE the new one loads,
//     so two faces are never visible at once and the card resizes in between.
//   · in notch mode the card is the same NotchShape as the bar.
PanelWindow {
    id: win

    property real startWidth: 160   // width of the clock pill / notch body
    property real startHeight: Theme.barHeight - 8
    property bool shown: false
    signal closed()

    readonly property bool notch: Prefs.islandShape === "notch"
    readonly property bool animate: Theme.animIsland > 0

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "narcisus-island"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // ── face history (for Esc = back) ──
    // The face actually painted. Lags IslandState.mode by one fade-out.
    property string face: ""
    property var trail: []
    property bool goingBack: false

    Component.onDestruction: IslandState.islandOpen = false

    Component.onCompleted: {
        IslandState.islandOpen = true;
        IslandState.closing = false;
        IslandState.mode = IslandState.startMode;
        IslandState.startMode = "peek";
        face = IslandState.mode;
    }

    function back() {
        const t = trail.slice();
        // Skip entries equal to the current face (A -> B -> A mid-fade).
        while (t.length > 0 && t[t.length - 1] === IslandState.mode) t.pop();
        if (t.length === 0) { trail = []; close(); return; }
        const prev = t.pop();
        trail = t;
        goingBack = true;
        IslandState.mode = prev;
        goingBack = false;
    }

    function close() {
        if (!shown) return;
        // Before the fold animation: anything holding hardware (Camera.qml) lets go now.
        IslandState.closing = true;
        shown = false;
        closeTimer.start();
    }

    Connections {
        target: IslandState
        function onCloseRequested() { win.close(); }
        function onBackRequested() { win.back(); }
        function onModeChanged() {
            if (IslandState.mode === win.face) return;
            // Remember where we came from (once, even if the mode changes twice mid-fade).
            if (!win.goingBack && win.face !== "" && win.trail[win.trail.length - 1] !== win.face)
                win.trail = win.trail.concat([win.face]);
            // Fade the old face out first, then swap (see swapTimer).
            if (win.animate && win.shown) swapTimer.restart();
            else win.face = IslandState.mode;
        }
    }

    Timer {
        id: swapTimer
        interval: Theme.animFast
        onTriggered: win.face = IslandState.mode
    }

    Timer {
        id: closeTimer
        // Springs have no fixed duration: leave time for the fold to land.
        interval: win.animate ? Theme.animIsland + 160 : 0
        onTriggered: win.closed()
    }

    Timer {
        interval: 10
        running: true
        onTriggered: win.shown = true
    }

    FocusScope {
        anchors.fill: parent
        focus: true

        // Pages that handle Esc themselves (notes editor) accept it first.
        Keys.onEscapePressed: win.back()

        // Click outside the card = close. Niri has no focus grab, so this window
        // IS the grab: it covers the whole screen (above the bar and every other
        // window, see WlrLayer.Overlay), is transparent, and sits under the card.
        // Any button counts, so a right or middle click on the desktop closes too.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: win.close()
        }

        // The card is laid out in logical pixels and scaled as a whole (Theme.uiScale).
        // The click-outside MouseArea above stays unscaled and covers the screen.
        Item {
        id: scaler
        width: parent.width / Theme.uiScale
        height: parent.height / Theme.uiScale
        scale: Theme.uiScale
        transformOrigin: Item.TopLeft

        Item {
            id: card

            readonly property Item item: content.item
            // Every face gets the same frame: Theme.cardPadX at the sides, cardPadTop
            // above and cardPadBottom below.
            readonly property real fullW: (item ? item.width : 320) + 2 * Theme.cardPadX
            readonly property real fullH: (item ? item.height : 120) + Theme.cardPadTop + Theme.cardPadBottom

            anchors.horizontalCenter: parent.horizontalCenter
            // Same top edge as the bar's capsules (strip.y + (barHeight - capHeight) / 2).
            y: win.notch ? 0 : Theme.snap(Theme.barMargin) + Theme.snap((Theme.barHeight - Theme.capHeight) / 2)
            width: win.shown ? fullW : win.startWidth
            height: win.shown ? fullH : win.startHeight

            // Rest -> open radius. Follows the height, so the corners round
            // themselves out as the card drops (no separate animation).
            readonly property real radius: win.notch
                ? Math.min(Theme.islandRadius, Math.max(Theme.notchRadius, height / 4))
                : Math.min(Theme.islandRadius, Math.max(Theme.pillRadius, height / 4))

            Behavior on width {
                enabled: win.animate
                SpringAnimation { spring: Theme.springW; damping: Theme.dampW; epsilon: 0.25 }
            }
            Behavior on height {
                enabled: win.animate
                SpringAnimation { spring: Theme.springH; damping: Theme.dampH; epsilon: 0.25 }
            }

            // ── background ──
            // Floating: a rounded card with a hairline border.
            Rectangle {
                visible: !win.notch
                anchors.fill: parent
                radius: card.radius
                color: win.shown ? Theme.ground : Theme.groundSurface
                border.width: 1
                border.color: Theme.border

                Behavior on color { ColorAnimation { duration: Theme.animIsland } }
            }

            // Notch: the bar's silhouette, unfolded. No border, so it melts
            // into the screen edge exactly like the notch at rest.
            NotchShape {
                visible: win.notch
                x: -flare
                width: parent.width + 2 * flare
                height: parent.height
                bottomRadius: card.radius
            }

            // Absorb clicks inside the card (they must not reach the backdrop).
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: content.forceActiveFocus()
            }

            Item {
                anchors.fill: parent
                clip: true

                Loader {
                    id: content
                    anchors.top: parent.top
                    anchors.topMargin: Theme.cardPadTop
                    anchors.horizontalCenter: parent.horizontalCenter
                    focus: true

                    // Visible only when the card is open AND the painted face
                    // is the requested one (i.e. not mid-swap).
                    opacity: win.shown && win.face === IslandState.mode ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }

                    source: win.face === "peek" ? "Peek.qml"
                        : win.face === "launcher" ? "Launcher.qml"
                        : win.face === "media" ? "MediaEq.qml"
                        : win.face === "dashboard" ? "Dashboard.qml"
                        : win.face === "keys" ? "../keys/KeySheet.qml"
                        : win.face === "packages" ? "Packages.qml"
                        : win.face === "" ? ""
                        : "AppView.qml"
                }
            }
        }
        }   // scaler
    }
}
