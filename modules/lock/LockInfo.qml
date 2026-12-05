import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.components
import qs.services

// Left column: weather, session facts, now playing.
Column {
    id: root

    spacing: 10

    readonly property var p: Media.active

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        onDateChanged: uptimeFile.reload()
    }

    property string uptime: ""

    // /proc/uptime, re-read once a minute with the clock.
    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        onLoaded: {
            const m = Math.floor(parseFloat(text()) / 60);
            root.uptime = Math.floor(m / 60) + " h " + (m % 60) + " min";
        }
    }

    LockCard {
        width: parent.width
        height: 120

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            text: Weather.place
            font.pixelSize: 16
            font.bold: true
            color: Theme.accentText
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 52
            spacing: 16

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.ready ? Weather.icon(Weather.code, Weather.isDay) : ""
                font.pixelSize: 36
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Txt {
                    text: Weather.ready ? Math.round(Weather.temp) + "°  " + Weather.describe(Weather.code)
                        : Weather.error ? "No connection" : "Loading…"
                    font.pixelSize: 13
                    font.bold: true
                }
                Txt {
                    visible: Weather.ready
                    text: "H " + Math.round(Weather.hi) + "°  L " + Math.round(Weather.lo) + "°"
                    color: Theme.textDim
                    font.pixelSize: 11
                }
            }
        }
    }

    LockCard {
        width: parent.width
        height: 170

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9

            Txt { text: "narcisus"; color: Theme.accentText; font.bold: true; font.pixelSize: 14 }
            Txt { text: "WM    : niri" }
            Txt { text: "USER  : " + Quickshell.env("USER") }
            Txt { text: "UP    : " + root.uptime }

            Row {
                spacing: 8
                Repeater {
                    model: [Theme.surfaceHi, Theme.accent, Theme.accentText, Theme.good, Theme.warn, Theme.bad, Theme.text]
                    delegate: Rectangle {
                        required property color modelData
                        width: 16
                        height: 16
                        radius: 8
                        color: modelData
                    }
                }
            }
        }
    }

    LockCard {
        width: parent.width
        height: root.height - 310

        Txt {
            x: 14
            y: 10
            text: "Now playing"
            color: Theme.textDim
            font.pixelSize: 11
        }

        Txt {
            anchors.centerIn: parent
            visible: !root.p
            text: "Nothing playing"
            color: Theme.textMuted
        }

        Column {
            visible: !!root.p
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 8

            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.p?.trackTitle || "Unknown"
                font.pixelSize: 14
                font.bold: true
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.p?.trackArtist || root.p?.identity || ""
                color: Theme.textDim
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                IconButton {
                    icon: ""
                    onClicked: if (root.p?.canGoPrevious) root.p.previous()
                }
                IconButton {
                    icon: root.p?.isPlaying ? "" : ""
                    onClicked: if (root.p?.canTogglePlaying) root.p.togglePlaying()
                }
                IconButton {
                    icon: ""
                    onClicked: if (root.p?.canGoNext) root.p.next()
                }
            }
        }
    }
}
