import QtQuick
import Quickshell
import qs.config
import qs.components

// Impasto-style monthly calendar: header "December 2026", ‹ ›,
// weekday row M T W T F S S, 6×7 grid, today = blue circle.
// Scroll / ← → = change month, "Today" = back to the current month.
Column {
    id: root

    width: 268
    spacing: 10

    // Date cell height; the dashboard uses a smaller one.
    property int cellH: 32
    focus: true

    Keys.onLeftPressed: shift(-1)
    Keys.onRightPressed: shift(1)

    // Only used for "today"; hourly precision is plenty.
    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    readonly property var today: clock.date
    property int year: new Date().getFullYear()
    property int month: new Date().getMonth()

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"]
    readonly property var dayNames: ["M", "T", "W", "T", "F", "S", "S"]

    // Monday as the first day of the week.
    readonly property int offset: (new Date(year, month, 1).getDay() + 6) % 7
    readonly property bool isCurrentMonth: year === today.getFullYear() && month === today.getMonth()
    readonly property real cellW: width / 7

    function shift(delta) {
        let m = month + delta, y = year;
        if (m < 0) { m = 11; y--; }
        else if (m > 11) { m = 0; y++; }
        year = y;
        month = m;
    }

    function goToday() {
        year = today.getFullYear();
        month = today.getMonth();
    }

    // Header
    Item {
        width: root.width
        height: 26

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Txt {
                text: root.monthNames[root.month]
                font.pixelSize: 14
                font.bold: true
            }
            Txt {
                text: root.year
                font.pixelSize: 14
                color: Theme.textDim
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: 6
                text: "Today"
                color: Theme.accent
                visible: !root.isCurrentMonth
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.goToday()
                }
            }
            IconButton {
                icon: "󰅁"
                onClicked: root.shift(-1)
            }
            IconButton {
                icon: "󰅂"
                onClicked: root.shift(1)
            }
        }
    }

    // Weekday names
    Row {
        Repeater {
            model: root.dayNames
            delegate: Txt {
                required property string modelData
                width: root.cellW
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                font.pixelSize: 10
                color: Theme.textDim
            }
        }
    }

    // Date grid
    Grid {
        id: grid
        columns: 7

        Repeater {
            model: 42

            delegate: Item {
                id: cell
                required property int index
                readonly property var d: new Date(root.year, root.month, 1 - root.offset + index)
                readonly property bool inMonth: d.getMonth() === root.month
                readonly property bool isToday: d.getFullYear() === root.today.getFullYear()
                    && d.getMonth() === root.today.getMonth()
                    && d.getDate() === root.today.getDate()

                width: root.cellW
                height: root.cellH

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(28, root.cellH - 2)
                    height: width
                    radius: width / 2
                    color: Theme.accent
                    visible: cell.isToday
                }

                Txt {
                    anchors.centerIn: parent
                    text: cell.d.getDate()
                    font.bold: cell.isToday
                    color: cell.isToday ? "#ffffff"
                        : cell.inMonth ? Theme.text : Theme.textMuted
                }
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => root.shift(e.angleDelta.y > 0 ? -1 : 1)
        }
    }
}
