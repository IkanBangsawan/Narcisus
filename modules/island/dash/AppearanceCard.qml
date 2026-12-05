import QtQuick
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services

// Current wallpaper preview (awww). Click = random wallpaper.
// The image is decoded small (sourceSize) so it doesn't bloat RAM.
ClippingRectangle {
    id: root

    radius: 16
    color: Theme.card
    border.width: 1
    border.color: Theme.border

    readonly property string fileName: SysState.wallpaper.split("/").pop()

    Image {
        anchors.fill: parent
        source: SysState.wallpaper !== "" ? "file://" + SysState.wallpaper : ""
        sourceSize.width: 480
        sourceSize.height: 400
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 60
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: "#e6000000" }
        }
    }

    Column {
        anchors.left: parent.left
        anchors.right: chev.left
        anchors.bottom: parent.bottom
        anchors.margins: 12

        Txt {
            text: "Appearance"
            font.bold: true
        }
        Txt {
            width: parent.width
            text: root.fileName !== "" ? root.fileName : "Click for a random wallpaper"
            font.pixelSize: 9
            color: Theme.textDim
            elide: Text.ElideMiddle
        }
    }

    Txt {
        id: chev
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        text: "\uf074"
        color: Theme.textDim
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: SysState.randomWallpaper()
    }
}
