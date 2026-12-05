import QtQuick
import qs.config
import qs.services

// Header row shared by the island faces:  [‹]  icon  Title ............ [actions]
// Same height, icon size and type as the dashboard header, so moving between
// faces never changes how the top of the card looks.
// The back button asks the island to step back (same as Esc).
//
//   IslandHeader { width: parent.width; icon: "\uf001"; title: "Music"
//                  Button { text: "Flat" } }          // children = actions on the right
Item {
    id: root

    property string icon: ""
    property string title: ""
    property bool back: true
    signal backClicked()

    default property alias actions: actionRow.data

    height: Theme.headerHeight

    IconButton {
        id: backBtn
        visible: root.back
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: Theme.controlSize
        implicitHeight: Theme.controlSize
        icon: "\uf053"
        onClicked: {
            root.backClicked();
            IslandState.backRequested();
        }
    }

    Row {
        anchors.left: backBtn.visible ? backBtn.right : parent.left
        anchors.leftMargin: backBtn.visible ? 8 : 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Txt {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: Theme.accent
            font.pixelSize: Theme.iconSize
        }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            font.pixelSize: Theme.fontSection
            font.bold: true
        }
    }

    Row {
        id: actionRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
    }
}
