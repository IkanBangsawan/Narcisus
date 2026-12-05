import QtQuick
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.config
import qs.components
import qs.services

// Music player + 10-band equalizer (island face "media").
// Opened from the bar's music pill or: qs -p ~/Narcisus ipc call media toggle
// Loaded by Island.qml's face Loader only while open (0 MB when closed).
//   top    : vinyl with an accent ring, title / artist, output device + player,
//            seekable progress bar, previous / play / next
//   bottom : 10 vertical band sliders and presets. The curve is real: it goes to
//            PipeWire through services/Eq.qml (filter-chain sink "Narcisus EQ").
// Keys: Space = play/pause, Left/Right = previous/next.
Item {
    id: root

    width: 420
    height: col.implicitHeight
    focus: true

    readonly property MprisPlayer p: Media.active
    readonly property bool playing: p?.isPlaying ?? false
    readonly property real ratio: p && p.length > 0 ? Math.min(1, p.position / p.length) : 0

    readonly property PwNode sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    Keys.onSpacePressed: if (root.p?.canTogglePlaying) root.p.togglePlaying()
    Keys.onLeftPressed: if (root.p?.canGoPrevious) root.p.previous()
    Keys.onRightPressed: if (root.p?.canGoNext) root.p.next()

    // MPRIS position does not tick on its own: refresh while playing (card is open).
    Timer {
        interval: Theme.lowPower ? 5000 : 1000
        repeat: true
        running: root.playing && !IslandState.closing
        onTriggered: root.p.positionChanged()
    }

    component Chip: Rectangle {
        id: chip
        property string icon
        property string label
        property real maxLabel: 120

        implicitHeight: 22
        implicitWidth: crow.implicitWidth + 16
        radius: 11
        color: Theme.surface
        border.width: 1
        border.color: Theme.border

        Row {
            id: crow
            anchors.centerIn: parent
            spacing: 5

            Txt { text: chip.icon; font.pixelSize: 10; color: Theme.accent }
            Txt {
                text: chip.label
                font.pixelSize: 10
                color: Theme.textDim
                width: Math.min(implicitWidth, chip.maxLabel)
                elide: Text.ElideRight
            }
        }
    }

    Column {
        id: col
        width: root.width
        spacing: 14

        // Same header as every other face (back = Esc, one level up).
        IslandHeader {
            width: parent.width
            icon: "\uf001"
            title: "Music & Equalizer"
        }

        // ── player ──
        Row {
            width: parent.width
            height: 140
            spacing: 16

            // Vinyl + ring
            Item {
                id: vinyl
                width: 140
                height: 140

                // Visualizer ring: ticks breathe while playing (no audio capture, so it is
                // a rhythm, not a spectrum; zero cost when paused).
                Repeater {
                    model: 36

                    delegate: Item {
                        id: tick
                        required property int index
                        property real amp: 3 + (index * 7) % 9

                        x: 70
                        y: 70
                        rotation: index * 10

                        SequentialAnimation on amp {
                            running: root.playing && !Theme.lowPower
                            loops: Animation.Infinite
                            NumberAnimation { to: 12; duration: 240 + (tick.index * 53) % 300; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 3; duration: 300 + (tick.index * 71) % 280; easing.type: Easing.InOutSine }
                        }

                        Rectangle {
                            x: -1.5
                            width: 3
                            radius: 1.5
                            height: root.playing ? tick.amp : 3
                            y: -(58 + height)
                            color: Theme.accent
                            opacity: root.playing ? 0.9 : 0.35
                        }
                    }
                }

                // The record
                Item {
                    id: disc
                    anchors.centerIn: parent
                    width: 108
                    height: 108

                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 5000
                        loops: Animation.Infinite
                        running: root.playing && !Theme.lowPower
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "#0b0b0d"
                        border.width: 1
                        border.color: Theme.border
                    }

                    Repeater {
                        model: [0.92, 0.80, 0.68]

                        delegate: Rectangle {
                            required property real modelData
                            anchors.centerIn: parent
                            width: disc.width * modelData
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: "#1d1d22"
                        }
                    }

                    ClippingRectangle {
                        anchors.centerIn: parent
                        width: 58
                        height: 58
                        radius: 29
                        color: Theme.surfaceHi

                        Txt {
                            anchors.centerIn: parent
                            text: ""
                            font.pixelSize: 18
                            color: Theme.textDim
                            visible: art.status !== Image.Ready
                        }

                        Image {
                            id: art
                            anchors.fill: parent
                            source: root.p?.trackArtUrl ?? ""
                            sourceSize.width: 116
                            sourceSize.height: 116
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 9
                        height: 9
                        radius: 4.5
                        color: Theme.ground
                        border.width: 1
                        border.color: Theme.border
                    }
                }
            }

            // Title, artist, chips
            Column {
                width: parent.width - vinyl.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Txt {
                    width: parent.width
                    text: root.p ? (root.p.trackTitle || "Unknown") : "Nothing playing"
                    font.pixelSize: 16
                    font.bold: true
                    color: root.p ? Theme.text : Theme.textDim
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Txt {
                    width: parent.width
                    visible: !!root.p
                    text: root.p?.trackArtist || root.p?.trackAlbum || ""
                    font.pixelSize: 12
                    color: Theme.textDim
                    elide: Text.ElideRight
                }

                Row {
                    spacing: 6

                    Chip {
                        icon: Eq.active ? "" : ""
                        label: root.sink?.description || root.sink?.nickname || "No output"
                        maxLabel: 112
                    }
                    Chip {
                        visible: !!root.p
                        icon: ""
                        label: root.p?.identity ?? ""
                        maxLabel: 70
                    }
                }
            }
        }

        // ── progress (click or drag to seek) ──
        Item {
            id: prog
            width: parent.width
            height: 14

            property real seekTo: 0
            readonly property real shown: seek.pressed ? seekTo : root.ratio

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: 2
                color: Theme.surfaceHi
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * prog.shown
                height: 4
                radius: 2
                color: Theme.accent
            }
            Rectangle {
                x: Math.max(0, Math.min(parent.width - width, parent.width * prog.shown - width / 2))
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: Theme.accent
                visible: root.p?.canSeek ?? false
            }

            MouseArea {
                id: seek
                anchors.fill: parent
                enabled: root.p?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor
                onPressed: e => prog.seekTo = Math.max(0, Math.min(1, e.x / width))
                onPositionChanged: e => { if (pressed) prog.seekTo = Math.max(0, Math.min(1, e.x / width)); }
                onReleased: root.p.position = prog.seekTo * root.p.length
            }
        }

        // ── times + transport ──
        Item {
            width: parent.width
            height: 34

            Txt {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: Media.fmt(prog.shown * (root.p?.length ?? 0))
                font.pixelSize: 11
                color: Theme.textDim
            }

            Row {
                anchors.centerIn: parent
                spacing: 12

                IconButton {
                    implicitWidth: 34
                    implicitHeight: 34
                    icon: ""
                    enabled: root.p?.canGoPrevious ?? false
                    onClicked: root.p.previous()
                }
                Rectangle {
                    width: 38
                    height: 38
                    radius: 19
                    color: Theme.accent
                    opacity: root.p ? 1 : 0.4
                    scale: playMouse.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 90 } }

                    Txt {
                        anchors.centerIn: parent
                        text: root.playing ? "" : ""
                        font.pixelSize: Theme.iconSize
                        color: Theme.inkOnAccent
                    }
                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        enabled: root.p?.canTogglePlaying ?? false
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.p.togglePlaying()
                    }
                }
                IconButton {
                    implicitWidth: 34
                    implicitHeight: 34
                    icon: ""
                    enabled: root.p?.canGoNext ?? false
                    onClicked: root.p.next()
                }
            }

            Txt {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Media.fmt(root.p?.length)
                font.pixelSize: 11
                color: Theme.textDim
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.surfaceHi }

        // ── equalizer header ──
        Item {
            width: parent.width
            height: 30

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: "Equalizer"
                font.pixelSize: 14
                font.bold: true
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Eq.dirty ? "" : ""
                    label: Eq.dirty ? "Editing" : "Saved"
                    maxLabel: 60
                }
                Button {
                    text: "Flat"
                    icon: ""
                    enabled: Eq.preset !== "flat"
                    onClicked: Eq.reset()
                }
                Button {
                    text: Eq.active ? "EQ on" : "EQ off"
                    primary: Eq.active
                    onClicked: Eq.setActive(!Eq.active)
                }
            }
        }

        // PipeWire has to load the new sink once.
        Rectangle {
            visible: Eq.needsRestart || Eq.lastError !== ""
            width: parent.width
            height: visible ? 36 : 0
            radius: 10
            color: Theme.card
            border.width: 1
            border.color: Eq.lastError !== "" ? Theme.bad : Theme.warn

            Txt {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: fix.visible ? fix.left : parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: Eq.lastError !== "" ? Eq.lastError : "PipeWire must restart once to load the EQ."
                font.pixelSize: 11
                color: Theme.textDim
                elide: Text.ElideRight
            }
            Button {
                id: fix
                visible: Eq.needsRestart
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 28
                text: "Restart"
                primary: true
                onClicked: Eq.restartPipewire()
            }
        }

        // ── 10 bands ──
        Row {
            width: parent.width

            Repeater {
                model: 10

                delegate: Item {
                    id: band
                    required property int index
                    readonly property real gain: Eq.bands[index] ?? 0
                    // Centre of the handle for a gain: +12 at the top, -12 at the bottom.
                    readonly property real handleY: (12 - gain) / 24 * trk.height

                    width: root.width / 10
                    height: 148

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: (band.gain > 0 ? "+" : "") + band.gain
                        font.pixelSize: 9
                        color: band.gain !== 0 ? Theme.accentText : Theme.textMuted
                    }

                    Item {
                        id: trk
                        y: 18
                        width: parent.width
                        height: 106

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 4
                            height: parent.height
                            radius: 2
                            color: Theme.surfaceHi
                        }
                        // 0 dB mark
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: trk.height / 2
                            width: 16
                            height: 1
                            color: Theme.textMuted
                        }
                        // Fill from 0 dB to the handle
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.min(band.handleY, trk.height / 2)
                            width: 4
                            height: Math.abs(band.handleY - trk.height / 2)
                            radius: 2
                            color: Theme.accent
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: band.handleY - 7
                            width: 14
                            height: 14
                            radius: 7
                            color: Theme.accent
                            border.width: 2
                            border.color: Theme.ground
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor

                            function setFromY(my) {
                                const r = 1 - Math.max(0, Math.min(1, my / trk.height));
                                Eq.setBand(band.index, -12 + r * 24);
                            }

                            onPressed: e => setFromY(e.y)
                            onPositionChanged: e => { if (pressed) setFromY(e.y); }
                            onReleased: Eq.commit()
                            onDoubleClicked: { Eq.setBand(band.index, 0); Eq.commit(); }
                            onWheel: e => Eq.setBand(band.index, band.gain + (e.angleDelta.y > 0 ? 1 : -1))
                        }
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 130
                        text: Eq.freqLabels[band.index]
                        font.pixelSize: 10
                        color: Theme.textDim
                    }
                }
            }
        }

        // ── presets ──
        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: Eq.presetOrder

                delegate: Rectangle {
                    id: chipP
                    required property string modelData
                    readonly property bool active: Eq.preset === modelData

                    width: pl.implicitWidth + 22
                    height: 26
                    radius: 13
                    color: active ? Theme.accentBg : pm.containsMouse ? Theme.surfaceHi : Theme.surface
                    border.width: 1
                    border.color: active ? Theme.accent : Theme.border

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Txt {
                        id: pl
                        anchors.centerIn: parent
                        text: Eq.presetNames[chipP.modelData]
                        font.pixelSize: 11
                        color: chipP.active ? Theme.accentText : Theme.text
                    }
                    MouseArea {
                        id: pm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Eq.setPreset(chipP.modelData)
                    }
                }
            }
        }
    }
}
