import QtQuick
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.config
import qs.components
import qs.services

// Media player: cover, title, artist, progress (click to seek), prev/play/next.
Card {
    id: root

    readonly property MprisPlayer p: Media.active
    readonly property real ratio: p && p.length > 0 ? Math.min(1, p.position / p.length) : 0

    // MPRIS position doesn't update on its own; refresh it every second,
    // only while playing AND the dashboard is open.
    Timer {
        interval: Theme.lowPower ? 5000 : 1000
        repeat: true
        running: root.p?.isPlaying ?? false
        onTriggered: root.p.positionChanged()
    }

    Txt {
        anchors.centerIn: parent
        visible: !root.p
        text: "Nothing playing"
        color: Theme.textDim
    }

    Item {
        anchors.fill: parent
        anchors.margins: 12
        visible: !!root.p

        ClippingRectangle {
            id: art
            width: 44
            height: 44
            radius: 10
            color: Theme.surfaceHi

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
                sourceSize.width: 88
                sourceSize.height: 88
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        Column {
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.verticalCenter: art.verticalCenter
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

        Item {
            id: prog
            anchors.top: art.bottom
            anchors.topMargin: 12
            width: parent.width
            height: 4

            Rectangle {
                anchors.fill: parent
                radius: 2
                color: Theme.surfaceHi
            }
            Rectangle {
                width: parent.width * root.ratio
                height: parent.height
                radius: 2
                color: Theme.accent
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: root.p?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor
                onClicked: e => root.p.position = Math.max(0, Math.min(1, (e.x - 6) / prog.width)) * root.p.length
            }
        }

        Item {
            anchors.top: prog.bottom
            anchors.topMargin: 4
            width: parent.width
            height: 26

            Txt {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: Media.fmt(root.p?.position)
                font.pixelSize: 10
                color: Theme.textDim
            }

            Row {
                anchors.centerIn: parent
                spacing: 6

                IconButton {
                    icon: "\uf048"
                    enabled: root.p?.canGoPrevious ?? false
                    onClicked: root.p.previous()
                }
                IconButton {
                    icon: root.p?.isPlaying ? "\uf04c" : "\uf04b"
                    iconColor: Theme.text
                    onClicked: root.p.togglePlaying()
                }
                IconButton {
                    icon: "\uf051"
                    enabled: root.p?.canGoNext ?? false
                    onClicked: root.p.next()
                }
            }

            Txt {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Media.fmt(root.p?.length)
                font.pixelSize: 10
                color: Theme.textDim
            }
        }
    }
}
