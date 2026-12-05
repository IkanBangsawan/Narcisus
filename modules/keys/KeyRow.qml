import QtQuick
import qs.config
import qs.components

// One bind: action on the left, key caps on the right.
Item {
    id: root

    property var bind

    height: 28

    Txt {
        anchors.left: parent.left
        anchors.right: caps.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.bind.action
        elide: Text.ElideRight
        font.pixelSize: 11
    }

    Row {
        id: caps
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Repeater {
            model: root.bind.mods.concat([root.bind.key])

            delegate: Rectangle {
                id: cap
                required property string modelData
                width: Math.max(20, label.implicitWidth + 10)
                height: 20
                radius: 5
                color: Theme.surfaceHi

                Txt {
                    id: label
                    anchors.centerIn: parent
                    text: cap.modelData
                    font.pixelSize: 10
                }
            }
        }
    }
}
