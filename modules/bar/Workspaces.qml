import QtQuick
import qs.config
import qs.components
import qs.services

// Workspace dots: active = long blue capsule, has windows = white, empty = dim.
Pill {
    id: root

    required property string output
    readonly property var ws: Niri.workspacesFor(output)

    spacing: 5

    Repeater {
        // Model = count, so delegates are not recreated (width animation stays smooth).
        model: root.ws.length

        delegate: Rectangle {
            id: dot
            required property int index
            readonly property var w: root.ws[index]
            readonly property bool active: w?.is_active ?? false
            readonly property bool occupied: w ? Niri.occupied[w.id] === true : false

            anchors.verticalCenter: parent.verticalCenter
            readonly property bool numbers: Prefs.wsStyle === "numbers"

            width: active ? 22 : numbers ? 18 : 8
            height: numbers ? 18 : 8
            radius: height / 2
            color: active ? Theme.accent
                : numbers ? "transparent"
                : occupied ? Theme.text : Theme.textMuted

            Txt {
                visible: dot.numbers
                anchors.centerIn: parent
                text: dot.w?.idx ?? ""
                font.pixelSize: 11
                color: dot.active ? "#ffffff" : dot.occupied ? Theme.text : Theme.textDim
            }

            Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: if (dot.w) Niri.focusWorkspace(dot.w)
            }
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => Niri.action(e.angleDelta.y > 0 ? "focus-workspace-up" : "focus-workspace-down")
    }
}
