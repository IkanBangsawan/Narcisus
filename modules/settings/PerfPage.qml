import QtQuick
import qs.config
import qs.components
import qs.services

// Battery / Balanced / Performance: tuned profile + how lively the shell is.
Column {
    id: root

    spacing: Theme.sectionGap

    Component.onCompleted: SysState.refresh()

    readonly property var modes: [
        { id: "powersave",   icon: "", name: "Battery",
          info: "tuned: powersave · no animations, pet doesn't blink, slower media progress" },
        { id: "balanced",    icon: "", name: "Balanced",
          info: "tuned: balanced · normal animations" },
        { id: "performance", icon: "", name: "Performance",
          info: "tuned: throughput-performance · normal animations" }
    ]

    SectionTitle { text: "Performance mode" }

    Repeater {
        model: root.modes

        delegate: Rectangle {
            id: opt
            required property var modelData
            readonly property bool active: Prefs.perfMode === modelData.id

            width: root.width
            height: Theme.rowHeight
            radius: 12
            color: active ? Theme.accentBg : mouse.containsMouse ? Theme.surfaceHi : Theme.card
            border.width: 1
            border.color: active ? Theme.accent : Theme.border

            Txt {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                text: opt.modelData.icon
                font.pixelSize: 18
                color: opt.active ? Theme.accentText : Theme.textDim
            }

            Column {
                x: 52
                width: parent.width - 64
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Txt { text: opt.modelData.name; font.bold: true }
                Txt {
                    width: parent.width
                    text: opt.modelData.info
                    font.pixelSize: 10
                    color: Theme.textDim
                    elide: Text.ElideRight
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: SysState.setPerfMode(opt.modelData.id)
            }
        }
    }

    Txt {
        text: SysState.modeBusy ? "Switching…"
            : "Active tuned profile: " + (SysState.profile || "unavailable")
        color: Theme.textDim
        font.pixelSize: 11
    }

    Button {
        icon: Prefs.autoBattery ? "" : ""
        text: "Auto: Battery when unplugged, Balanced when charging"
        primary: Prefs.autoBattery
        onClicked: Prefs.autoBattery = !Prefs.autoBattery
    }
}
