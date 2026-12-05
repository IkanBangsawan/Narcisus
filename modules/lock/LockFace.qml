import QtQuick
import qs.config
import qs.components

// Face-unlock indicator, sits in the password pill next to the lock glyph.
//   idle     : dim camera, click = scan
//   scanning : camera breathing softly inside a ring that fades outward
//   failed   : cross + reason under the pill, click = scan again
//   ok       : check mark
// Hidden when face unlock is off (LockContext.faceState === "off").
// The pulse is one animated number, running only while scanning; in battery
// mode (Theme.lowPower) it stays still.
Item {
    id: root

    required property LockContext context

    readonly property string phase: context.faceState
    readonly property bool scanning: phase === "scanning"
    readonly property bool animated: scanning && !Theme.lowPower

    property real pulse: 0

    visible: phase !== "off"
    width: 22
    height: 22

    onScanningChanged: if (!scanning) pulse = 0

    SequentialAnimation on pulse {
        running: root.animated
        loops: Animation.Infinite

        NumberAnimation { from: 0; to: 1; duration: 1100; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 1100; easing.type: Easing.InOutSine }
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.animated
        width: 14 + 10 * root.pulse
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.accent
        opacity: 0.7 * (1 - root.pulse)
    }

    Txt {
        anchors.centerIn: parent
        text: root.phase === "ok" ? "\uf00c" : root.phase === "failed" ? "\uf00d" : "\uf030"
        font.pixelSize: 13
        color: root.phase === "ok" ? Theme.good
            : root.phase === "failed" ? Theme.bad
            : root.scanning ? Theme.accentText : Theme.textDim
        opacity: root.scanning ? 0.6 + 0.4 * root.pulse : 1

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    // Reason for the failure, under the password pill (this item sits at x 38 in
    // a 280 px pill). Hidden while the password has its own message there.
    Txt {
        x: -root.x
        y: root.height + 17
        width: root.parent ? root.parent.width : 280
        visible: root.phase === "failed" && root.context.message === ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: root.context.faceError
        color: Theme.warn
        font.pixelSize: 11
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        enabled: root.phase === "idle" || root.phase === "failed"
        cursorShape: Qt.PointingHandCursor
        onClicked: root.context.scanFace()
    }
}
