import QtQuick
import Quickshell
import qs.config
import qs.components

// Center slot of the bar. Later this pill grows into the island
// (calendar, games, pet) when clicked.
Pill {
    id: root

    signal clicked()

    // precision Minutes = updates once per minute, not every second.
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Txt {
        text: Qt.formatDateTime(clock.date, "ddd d MMM")
        color: Theme.textDim
    }

    Txt {
        text: Qt.formatDateTime(clock.date, "HH:mm")
        font.bold: true
    }

    MouseArea {
        parent: root
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
