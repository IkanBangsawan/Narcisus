import QtQuick
import qs.config

// Text field with a placeholder and a note on the right (e.g. a count).
Rectangle {
    id: root

    property alias text: input.text
    property alias input: input
    property string placeholder: "Search"
    property string note: ""
    signal keyPressed(var event)   // set event.accepted to consume it
    signal accepted()

    height: 32
    radius: 10
    color: Theme.surface
    border.width: 1
    border.color: input.activeFocus ? Theme.accent : Theme.border

    TextInput {
        id: input
        anchors.left: parent.left
        anchors.right: noteText.left
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        focus: true
        clip: true
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        color: Theme.text
        onAccepted: root.accepted()
        Keys.onPressed: e => root.keyPressed(e)

        Txt {
            visible: input.text === ""
            text: root.placeholder
            color: Theme.textDim
        }
    }

    Txt {
        id: noteText
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.note
        color: Theme.textDim
        font.pixelSize: 11
    }
}
