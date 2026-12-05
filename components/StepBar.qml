import QtQuick
import qs.config

// Horizontal slider for settings. Emits moved(value) while dragging; the owner
// stores it (value is rounded to `step`).
Item {
    id: root

    property real from: 0
    property real to: 1
    property real value: 0
    property real step: 1
    signal moved(real v)

    implicitWidth: 180
    implicitHeight: 24
    opacity: enabled ? 1 : 0.4

    readonly property real frac: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    function pick(mx) {
        const f = Math.max(0, Math.min(1, (mx - 8) / Math.max(1, width - 16)));
        const raw = from + f * (to - from);
        const v = Math.round(raw / step) * step;
        if (v !== value) moved(Math.max(from, Math.min(to, v)));
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 8
        width: parent.width - 16
        height: 6
        radius: 3
        color: Theme.surfaceHi

        Rectangle {
            width: parent.width * root.frac
            height: parent.height
            radius: 3
            color: Theme.accentSoft
        }
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 8 + (root.width - 16) * root.frac - width / 2
        width: 16
        height: 16
        radius: 8
        color: Theme.accent
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: e => root.pick(e.x)
        onPositionChanged: e => { if (pressed) root.pick(e.x); }
    }
}
