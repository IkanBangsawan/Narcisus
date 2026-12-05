import QtQuick
import qs.config

// Title of a Settings page: accent icon + bold title, the same on every page.
// (Control Centre and Launcher drew exactly this by hand; now it is one place.)
Row {
    id: root

    property string icon: ""
    property string title: ""

    spacing: 10

    Txt {
        visible: root.icon !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        color: Theme.accent
        font.pixelSize: Theme.fontTitle
    }
    Txt {
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        font.pixelSize: Theme.fontTitle
        font.bold: true
    }
}
