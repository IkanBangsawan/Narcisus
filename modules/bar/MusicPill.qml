import QtQuick
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.config
import qs.components
import qs.services

// Bar music pill (replaces the window title). MPRIS, event-driven.
//   click        -> open the Music & Equalizer card in the island
//   middle click -> play / pause
//   scroll       -> media volume   (Ctrl + scroll = previous / next track)
Item {
    id: root

    signal openRequested()

    // Widest the title box may grow, in logical px. The bar draws its whole strip
    // inside an Item scaled by Theme.uiScale, so this is maxWidth x uiScale on
    // screen: the cap follows the interface scale like everything else.
    property real maxWidth: Theme.musicMaxWidth

    readonly property MprisPlayer p: Media.active
    readonly property bool playing: p?.isPlaying ?? false

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        spacing: 7

        // Mini equalizer: moves while playing, rests otherwise.
        Item {
            width: 14
            height: 14
            anchors.verticalCenter: parent.verticalCenter

            Repeater {
                model: 3

                delegate: Rectangle {
                    id: bar
                    required property int index
                    property real amp: [5, 10, 7][index]

                    x: index * 5
                    width: 3
                    radius: 1.5
                    height: root.p ? bar.amp : 4
                    anchors.bottom: parent.bottom
                    color: root.p ? Theme.accent : Theme.textDim
                    opacity: root.playing ? 1 : 0.6

                    SequentialAnimation on amp {
                        running: root.playing && !Theme.lowPower
                        loops: Animation.Infinite
                        NumberAnimation { to: 13; duration: 280 + bar.index * 90; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 3; duration: 320 + bar.index * 70; easing.type: Easing.InOutSine }
                    }
                }
            }
        }

        // Album cover: only takes room when the player has one.
        ClippingRectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: art.status === Image.Ready
            width: visible ? 20 : 0
            height: 20
            radius: 10
            color: Theme.surfaceHi

            Image {
                id: art
                anchors.fill: parent
                source: root.p?.trackArtUrl ?? ""
                sourceSize.width: 40
                sourceSize.height: 40
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        // Title: the box fits the text exactly (no empty room after a short title)
        // and stops growing at root.maxWidth. A longer title shows "..." at rest and
        // scrolls (left to right as you read it) while the song plays.
        Item {
            id: marquee

            readonly property string title: root.p ? (root.p.trackTitle || root.p.identity || "Unknown") : "No Media"
            // Measured with TextMetrics, not with a hidden Text: it works the same
            // whether or not the text is on screen.
            readonly property real textW: Math.ceil(metrics.advanceWidth) + 2
            readonly property real targetW: Math.max(1, Math.min(root.maxWidth, textW))
            // Follows targetW with a short ease, so a new song slides the capsule
            // (and the notch around it) instead of snapping.
            property real boxW: targetW
            readonly property real overflowPx: Math.max(0, textW - targetW)
            readonly property bool scrolling: overflowPx > 0 && root.playing && !Theme.lowPower

            Behavior on boxW {
                enabled: !Theme.lowPower
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
            }

            TextMetrics {
                id: metrics
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                text: marquee.title
            }

            anchors.verticalCenter: parent.verticalCenter
            width: boxW
            height: shortTxt.implicitHeight
            clip: true

            onTitleChanged: { full.x = 0; if (anim.running) anim.restart(); }
            onScrollingChanged: full.x = 0

            // At rest (or short title): cut with "..."
            Txt {
                id: shortTxt
                visible: !marquee.scrolling
                width: marquee.boxW
                text: marquee.title
                color: root.p ? Theme.text : Theme.textDim
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            // Playing + too long: the whole title slides to show the end
            Txt {
                id: full
                visible: marquee.scrolling
                text: marquee.title
                color: Theme.text
                maximumLineCount: 1
            }

            SequentialAnimation {
                id: anim
                running: marquee.scrolling
                loops: Animation.Infinite

                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: full
                    property: "x"
                    from: 0
                    to: -(marquee.overflowPx + 8)
                    duration: (marquee.overflowPx + 8) * 35
                    easing.type: Easing.Linear
                }
                PauseAnimation { duration: 1200 }
                ScriptAction { script: full.x = 0 }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onClicked: e => {
            if (e.button === Qt.MiddleButton) {
                if (root.p?.canTogglePlaying) root.p.togglePlaying();
            } else {
                root.openRequested();
            }
        }

        onWheel: e => {
            const p = root.p;
            if (!p) return;
            const up = e.angleDelta.y > 0;
            if (e.modifiers & Qt.ControlModifier) {
                if (up && p.canGoPrevious) p.previous();
                else if (!up && p.canGoNext) p.next();
            } else if (p.volumeSupported) {
                p.volume = Math.max(0, Math.min(1, p.volume + (up ? 0.05 : -0.05)));
            } else if (up && p.canGoPrevious) {
                p.previous();
            } else if (!up && p.canGoNext) {
                p.next();
            }
        }
    }
}
