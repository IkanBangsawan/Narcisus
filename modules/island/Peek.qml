import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.config
import qs.components
import qs.services

// Peek (first click): big clock, date, weather, current song, battery & volume.
// Click anywhere (or Enter) = expand into the dashboard.
Item {
    id: root

    width: 320
    height: col.implicitHeight
    focus: true

    Keys.onReturnPressed: IslandState.mode = "dashboard"
    Keys.onEnterPressed: IslandState.mode = "dashboard"
    Keys.onSpacePressed: if (root.p) root.p.togglePlaying()

    Component.onCompleted: Weather.refresh()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property MprisPlayer p: Media.active

    readonly property PwNode sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    readonly property var bat: UPower.displayDevice
    readonly property real batPct: {
        const v = bat?.percentage ?? 0;
        return v > 1 ? v : v * 100;
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: IslandState.mode = "dashboard"
    }

    Column {
        id: col
        width: root.width
        spacing: 12

        // Clock + date + weather
        Item {
            width: parent.width
            height: 46

            Txt {
                id: time
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(clock.date, "HH:mm")
                font.pixelSize: 38
                font.bold: true
            }

            Column {
                anchors.left: time.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                Txt {
                    text: Qt.formatDateTime(clock.date, "dddd")
                    font.pixelSize: 11
                    color: Theme.textDim
                }
                Txt {
                    text: Qt.formatDateTime(clock.date, "d MMMM")
                    font.pixelSize: 14
                    font.bold: true
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                visible: Weather.ready

                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.icon(Weather.code, Weather.isDay)
                    font.pixelSize: 18
                    color: Theme.textDim
                }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(Weather.temp) + "°"
                    font.pixelSize: 16
                    font.bold: true
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.surfaceHi
        }

        // Current song
        Item {
            width: parent.width
            height: 42

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.p
                text: "Nothing playing"
                color: Theme.textDim
            }

            ClippingRectangle {
                id: art
                visible: !!root.p
                width: 40
                height: 40
                radius: 9
                color: Theme.surfaceHi
                anchors.verticalCenter: parent.verticalCenter

                Txt {
                    anchors.centerIn: parent
                    text: "\uf001"
                    color: Theme.textDim
                    visible: artImg.status !== Image.Ready
                }

                Image {
                    id: artImg
                    anchors.fill: parent
                    source: root.p?.trackArtUrl ?? ""
                    sourceSize.width: 80
                    sourceSize.height: 80
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Column {
                visible: !!root.p
                anchors.left: art.right
                anchors.leftMargin: 10
                anchors.right: playBtn.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Txt {
                    width: parent.width
                    text: root.p?.trackTitle || "Unknown"
                    font.bold: true
                    elide: Text.ElideRight
                }
                Txt {
                    width: parent.width
                    text: root.p?.trackArtist || root.p?.identity || ""
                    font.pixelSize: 11
                    color: Theme.textDim
                    elide: Text.ElideRight
                }
            }

            IconButton {
                id: playBtn
                visible: !!root.p
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: root.p?.isPlaying ? "\uf04c" : "\uf04b"
                onClicked: root.p.togglePlaying()
            }
        }

        // Network, battery & volume
        Row {
            spacing: 16

            Row {
                spacing: 5

                Txt {
                    text: Network.type === "wifi" ? "\uf1eb"
                        : Network.type === "ethernet" ? "\uf0e8" : "\uf127"
                    color: Theme.textDim
                    font.pixelSize: 11
                }
                Txt {
                    width: Math.min(implicitWidth, 130)
                    elide: Text.ElideRight
                    text: Network.type === "wifi" ? Network.name
                        : Network.type === "ethernet" ? "Ethernet" : "Offline"
                    color: Theme.textDim
                    font.pixelSize: 11
                }
            }

            Row {
                spacing: 5
                visible: root.bat?.isLaptopBattery ?? false

                Txt { text: "\uf240"; color: Theme.textDim; font.pixelSize: 11 }
                Txt { text: Math.round(root.batPct) + "%"; color: Theme.textDim; font.pixelSize: 11 }
            }

            Row {
                spacing: 5

                Txt {
                    text: root.sink?.audio?.muted ? "\uf026" : "\uf028"
                    color: Theme.textDim
                    font.pixelSize: 11
                }
                Txt {
                    text: Math.round((root.sink?.audio?.volume ?? 0) * 100) + "%"
                    color: Theme.textDim
                    font.pixelSize: 11
                }
            }
        }
    }
}
