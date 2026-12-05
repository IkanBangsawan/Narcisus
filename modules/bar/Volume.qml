import QtQuick
import Quickshell.Services.Pipewire
import qs.config
import qs.components

// Native PipeWire (no pactl/wpctl polling).
// Click = mute, scroll = volume ±5%.
Item {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    PwObjectTracker {
        objects: [root.sink]
    }

    Row {
        id: row
        spacing: 5

        Txt {
            font.pixelSize: Theme.iconSize
            color: root.muted ? Theme.textDim : Theme.text
            text: root.muted ? "󰝟"
                : root.volume < 0.34 ? "󰕿"
                : root.volume < 0.67 ? "󰖀" : "󰕾"
        }

        Txt {
            text: Math.round(root.volume * 100) + "%"
            color: root.muted ? Theme.textDim : Theme.text
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.sink?.ready) root.sink.audio.muted = !root.muted
        onWheel: e => {
            if (!root.sink?.ready) return;
            const step = e.angleDelta.y > 0 ? 0.05 : -0.05;
            root.sink.audio.volume = Math.max(0, Math.min(1, root.volume + step));
        }
    }
}
