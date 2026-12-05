import QtQuick
import qs.config

// Small round button with an icon (Nerd Font glyph).
Rectangle {
    id: root

    property string icon: ""
    property color iconColor: Theme.textDim
    property color hoverColor: Theme.surfaceHi
    signal clicked()

    implicitWidth: 24
    implicitHeight: 24
    radius: height / 2
    color: mouse.containsMouse ? hoverColor : "transparent"

    Behavior on color { ColorAnimation { duration: Theme.animFast } }

    Txt {
        anchors.centerIn: parent
        text: root.icon
        font.pixelSize: Theme.iconSize
        color: root.iconColor
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
