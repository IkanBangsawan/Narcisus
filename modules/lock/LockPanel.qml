import QtQuick
import qs.config

// Caelestia-like layout: info | clock, user, password | system.
// Side columns are dropped on narrow screens.
Rectangle {
    id: root

    required property LockContext context
    property bool wide: true

    readonly property int wideWidth: 940

    width: wide ? wideWidth : 380
    height: 520
    radius: 28
    color: Theme.ground
    border.width: 1
    border.color: Theme.border

    LockInfo {
        visible: root.wide
        x: 14
        y: 14
        width: 270
        height: parent.height - 28
    }

    LockCenter {
        context: root.context
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        width: root.wide ? 344 : parent.width - 28
        height: parent.height - 28
    }

    LockSystem {
        context: root.context
        visible: root.wide
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 14
        width: 270
        height: parent.height - 28
    }
}
