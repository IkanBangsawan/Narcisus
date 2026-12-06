import QtQuick
import qs.config
import qs.components
import qs.services

// Settings > Sleep & Lock.
//   Timers     : dim, lock, screen off, sleep. They are hypridle listeners;
//                services/IdleState.qml rewrites ~/.config/hypr/hypridle.conf and
//                restarts hypridle when one changes.
//   Keep awake : the same switch as the island (header button, Quick toggles tile).
//
// Inline components can't see this file's ids, so each gets what it needs as a property.
Item {
    id: root

    implicitHeight: body.height
    height: body.height

    // [{ v: seconds (or minutes), label }]
    readonly property var dimOpts: [
        { v: 0, label: "Off" }, { v: 15, label: "15s" }, { v: 30, label: "30s" },
        { v: 60, label: "1m" }, { v: 120, label: "2m" }, { v: 300, label: "5m" }
    ]
    readonly property var lockOpts: [
        { v: 0, label: "Never" }, { v: 60, label: "1m" }, { v: 120, label: "2m" }, { v: 300, label: "5m" },
        { v: 600, label: "10m" }, { v: 900, label: "15m" }, { v: 1800, label: "30m" }
    ]
    readonly property var offOpts: [
        { v: 0, label: "Never" }, { v: 120, label: "2m" }, { v: 300, label: "5m" },
        { v: 600, label: "10m" }, { v: 900, label: "15m" }, { v: 1800, label: "30m" }
    ]
    readonly property var sleepOpts: [
        { v: 0, label: "Never" }, { v: 300, label: "5m" }, { v: 600, label: "10m" }, { v: 900, label: "15m" },
        { v: 1800, label: "30m" }, { v: 3600, label: "1h" }, { v: 7200, label: "2h" }
    ]
    readonly property var awakeOpts: [
        { v: 0, label: "Never" }, { v: 30, label: "30m" }, { v: 60, label: "1h" },
        { v: 120, label: "2h" }, { v: 240, label: "4h" }
    ]

    // "5 min", "1 h", "off": the words next to a row's name.
    function words(seconds, never) {
        if (seconds <= 0) return never;
        if (seconds < 60) return seconds + " s";
        if (seconds < 3600) return (seconds / 60) + " min";
        return (seconds / 3600) + " h";
    }

    // ── building blocks ──

    component Label: Txt {
        color: Theme.textDim
        font.bold: true
        font.letterSpacing: 1.2
        font.pixelSize: 11
        topPadding: 6
    }

    component Note: Txt {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.pixelSize: 11
    }

    component Group: Rectangle {
        default property alias rows: col.data
        width: parent.width
        height: col.height
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        Column {
            id: col
            width: parent.width
        }
    }

    component SettingRow: Item {
        id: sr
        property string label
        property string reading
        property bool last: false
        default property alias control: holder.data
        width: parent.width
        height: Theme.rowHeight

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - holder.width - 50
            spacing: 2

            Txt { text: sr.label; font.pixelSize: 13 }
            Txt {
                visible: sr.reading !== ""
                width: parent.width
                text: sr.reading
                elide: Text.ElideRight
                color: Theme.textDim
                font.pixelSize: 10
            }
        }
        Item {
            id: holder
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: childrenRect.width
            height: childrenRect.height
        }
        Rectangle {
            visible: !sr.last
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.border
        }
    }

    // Pick one value of a few: options [{ v, label }].
    component Chips: Rectangle {
        id: seg
        property var options: []
        property int value: 0
        signal picked(int v)

        implicitWidth: chips.implicitWidth + 4
        implicitHeight: 36
        radius: 10
        color: Theme.surface
        border.width: 1
        border.color: Theme.border

        Row {
            id: chips
            anchors.centerIn: parent

            Repeater {
                model: seg.options

                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool active: modelData.v === seg.value

                    width: 46
                    height: 32
                    radius: 8
                    color: active ? Theme.accent : chipMouse.containsMouse ? Theme.surfaceHi : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Txt {
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        font.pixelSize: 12
                        font.bold: chip.active
                        color: chip.active ? "#ffffff" : Theme.textDim
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.picked(chip.modelData.v)
                    }
                }
            }
        }
    }

    Column {
        id: body
        width: parent.width
        spacing: 12

        // The page title is drawn by SettingsWindow.

        // ── timers ──
        Label { text: "TIMERS" }
        Note {
            text: "Counted from your last key press or mouse move. Each one is a hypridle listener: "
                + "changing a timer rewrites ~/.config/hypr/hypridle.conf and restarts hypridle. "
                + "They all wait while Keep awake is on."
        }

        Group {
            SettingRow {
                label: "Dim the screen"
                reading: Prefs.idleDim > 0 ? "After " + root.words(Prefs.idleDim, "") + ", down to 15% brightness" : "Never dims"

                Chips {
                    options: root.dimOpts
                    value: Prefs.idleDim
                    onPicked: v => IdleState.setTimer("idleDim", v)
                }
            }
            SettingRow {
                label: "Lock"
                reading: Prefs.idleLock > 0 ? "After " + root.words(Prefs.idleLock, "") + ", the Narcisus lock screen" : "Never locks by itself"

                Chips {
                    options: root.lockOpts
                    value: Prefs.idleLock
                    onPicked: v => IdleState.setTimer("idleLock", v)
                }
            }
            SettingRow {
                label: "Screen off"
                reading: Prefs.idleScreenOff > 0 ? "After " + root.words(Prefs.idleScreenOff, "") : "The screen stays on"

                Chips {
                    options: root.offOpts
                    value: Prefs.idleScreenOff
                    onPicked: v => IdleState.setTimer("idleScreenOff", v)
                }
            }
            SettingRow {
                label: "Sleep"
                reading: Prefs.idleSleep > 0 ? "Suspend after " + root.words(Prefs.idleSleep, "") : "Never suspends by itself"

                Chips {
                    options: root.sleepOpts
                    value: Prefs.idleSleep
                    onPicked: v => IdleState.setTimer("idleSleep", v)
                }
            }
            SettingRow {
                label: "Wait while audio plays"
                reading: Prefs.idleSkipAudio ? "Music or a video keeps the timers from firing" : "Timers fire even while something plays"
                last: true

                ToggleSwitch {
                    checked: Prefs.idleSkipAudio
                    onToggled: v => IdleState.setSkipAudio(v)
                }
            }
        }

        Row {
            spacing: 10

            Button {
                text: "Back to defaults"
                onClicked: IdleState.resetTimers()
            }
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: IdleState.status
                color: Theme.textMuted
                font.pixelSize: 11
            }
        }

        // ── keep awake ──
        Label { text: "KEEP AWAKE" }
        Note {
            text: "Holds an idle inhibitor (systemd-inhibit): no dim, lock, screen off or sleep while it is on. "
                + "Also in the island: the coffee button in the dashboard header, and the Keep awake tile. "
                + "It is off again after a restart. Closing the lid still sleeps."
        }

        Group {
            SettingRow {
                label: "Keep awake"
                reading: IdleState.keepAwake ? "On (" + IdleState.limitLabel.toLowerCase() + ")" : "Off"

                ToggleSwitch {
                    checked: IdleState.keepAwake
                    onToggled: v => IdleState.setKeepAwake(v)
                }
            }
            SettingRow {
                label: "Turn off by itself after"
                reading: Prefs.keepAwakeMinutes > 0
                    ? "Back to normal after " + IdleState.fmtMinutes(Prefs.keepAwakeMinutes)
                    : "Stays on until you turn it off"
                last: true

                Chips {
                    options: root.awakeOpts
                    value: Prefs.keepAwakeMinutes
                    onPicked: v => Prefs.keepAwakeMinutes = v
                }
            }
        }
    }
}
