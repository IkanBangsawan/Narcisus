import QtQuick
import qs.config
import qs.components
import qs.services

// Notification history from mako.
Card {
    id: root

    Component.onCompleted: Notifs.refresh()

    Txt {
        id: title
        x: 16
        y: 14
        text: "Notifications"
        font.pixelSize: 14
        font.bold: true
    }

    IconButton {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: title.verticalCenter
        visible: Notifs.items.length > 0
        icon: "\uf12d"
        onClicked: Notifs.clear()
    }

    Txt {
        anchors.centerIn: parent
        visible: Notifs.items.length === 0
        text: "Nothing new"
        color: Theme.textDim
    }

    ListView {
        anchors.top: title.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 10
        spacing: 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Notifs.items

        delegate: Rectangle {
            id: n
            required property var modelData

            width: ListView.view.width
            height: body.implicitHeight + 20
            radius: 12
            color: Theme.surface

            Column {
                id: body
                x: 10
                y: 10
                width: parent.width - 20
                spacing: 2

                Txt {
                    width: parent.width
                    text: n.modelData.app
                    font.pixelSize: 9
                    color: Theme.textDim
                    elide: Text.ElideRight
                    visible: text !== ""
                }
                Txt {
                    width: parent.width
                    text: n.modelData.summary
                    font.pixelSize: 11
                    font.bold: true
                    elide: Text.ElideRight
                }
                Txt {
                    width: parent.width
                    text: n.modelData.body
                    font.pixelSize: 10
                    color: Theme.textDim
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    visible: text !== ""
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
