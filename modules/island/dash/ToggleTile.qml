import QtQuick
import qs.config
import qs.components

// Quick toggle tile (Wi-Fi, Bluetooth, ...). Left click = toggle,
// right click = secondary action (e.g. open settings) if there is one.
Rectangle {
    id: root

    property string icon
    property string title
    property string subtitle
    property bool active: false
    property bool chevron: false
    signal toggled()
    signal secondary()

    width: 116
    height: 52
    radius: 14
    color: active ? Theme.accentBg : mouse.containsMouse ? Theme.surfaceHi : Theme.card
    border.width: 1
    border.color: active ? Theme.accentSoft : Theme.border
    scale: mouse.pressed ? 0.97 : 1

    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 90 } }

    Rectangle {
        id: dot
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: root.active ? Theme.accent : Theme.surfaceHi

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Txt {
            anchors.centerIn: parent
            text: root.icon
            font.pixelSize: 13
            color: root.active ? "#ffffff" : Theme.textDim
        }
    }

    Column {
        anchors.left: dot.right
        anchors.leftMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: root.chevron ? 18 : 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        Txt {
            width: parent.width
            text: root.title
            font.pixelSize: 11
            font.bold: true
            elide: Text.ElideRight
        }
        Txt {
            width: parent.width
            text: root.subtitle
            font.pixelSize: 9
            color: root.active ? Theme.accentText : Theme.textDim
            elide: Text.ElideRight
        }
    }

    Txt {
        visible: root.chevron
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: "\uf054"
        font.pixelSize: 8
        color: Theme.textDim
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => {
            if (e.button === Qt.RightButton) root.secondary();
            else root.toggled();
        }
    }
}
