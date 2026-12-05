import QtQuick
import qs.config

// Pill button: Impasto style (dark, or primary = blue).
Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property bool primary: false
    signal clicked()

    implicitWidth: row.implicitWidth + 24
    implicitHeight: Theme.controlHeight
    radius: height / 2
    color: primary ? Theme.accent
        : mouse.containsMouse ? Theme.surfaceHi : Theme.surface
    opacity: enabled ? 1 : 0.4
    scale: mouse.pressed ? 0.96 : 1

    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: 90 } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Txt {
            visible: root.icon !== ""
            text: root.icon
            color: root.primary ? Theme.inkOnAccent : Theme.textDim
        }
        Txt {
            text: root.text
            color: root.primary ? Theme.inkOnAccent : Theme.text
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
