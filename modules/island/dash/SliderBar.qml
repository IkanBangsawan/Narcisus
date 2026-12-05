import QtQuick
import qs.config
import qs.components

// Large slider (volume / brightness): drag, click, or scroll.
Rectangle {
    id: root

    property real value: 0         // 0..1
    property string icon
    signal moved(real v)

    width: 240
    height: 40
    radius: 20
    color: Theme.card
    border.width: 1
    border.color: Theme.border

    Rectangle {
        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, root.value)))
        height: parent.height
        radius: parent.radius
        color: Theme.accentSoft

        Behavior on width {
            enabled: !drag.pressed
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
    }

    Txt {
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        font.pixelSize: 13
    }

    Txt {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(root.value * 100) + "%"
        font.bold: true
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        function set(x) {
            root.moved(Math.max(0, Math.min(1, x / width)));
        }

        onPressed: e => set(e.x)
        onPositionChanged: e => { if (pressed) set(e.x); }
        onWheel: e => root.moved(Math.max(0, Math.min(1, root.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
