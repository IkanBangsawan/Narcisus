import QtQuick
import qs.config
import qs.components
import qs.services

// Click = open nmtui (same as the friend's waybar).
Item {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        spacing: 5

        Txt {
            font.pixelSize: Theme.iconSize
            text: Network.type === "wifi" ? "󰤨"
                : Network.type === "ethernet" ? "󰈀" : "󰤭"
            color: Network.type === "none" ? Theme.textDim : Theme.text
        }

        Txt {
            visible: Network.type === "wifi"
            text: Network.name
            elide: Text.ElideRight
            width: Math.min(implicitWidth, Theme.labelMaxWidth)
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: Network.openSettings()
    }
}
