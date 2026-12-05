import QtQuick
import qs.config
import qs.components
import qs.services

// Right column: CPU, temperature, RAM, disk, and notifications.
// Notification text is deliberately not shown: anyone can read a locked screen.
Column {
    id: root

    required property LockContext context

    spacing: 10

    // app name -> count
    readonly property var apps: {
        const m = {};
        for (const n of Notifs.items) {
            const k = n.app || "Other";
            m[k] = (m[k] ?? 0) + 1;
        }
        return Object.keys(m).map(k => ({ app: k, count: m[k] }));
    }

    Grid {
        id: gauges
        columns: 2
        spacing: 10

        LockGauge {
            width: (root.width - 10) / 2; height: 110
            icon: ""
            value: root.context.cpu
            label: Math.round(root.context.cpu * 100) + "%"
        }
        LockGauge {
            width: (root.width - 10) / 2; height: 110
            icon: ""
            value: root.context.temp / 100
            label: root.context.temp > 0 ? Math.round(root.context.temp) + "°C" : "n/a"
        }
        LockGauge {
            width: (root.width - 10) / 2; height: 110
            icon: ""
            value: root.context.ram
            label: Math.round(root.context.ram * 100) + "%"
        }
        LockGauge {
            width: (root.width - 10) / 2; height: 110
            icon: ""
            value: root.context.disk
            label: Math.round(root.context.disk * 100) + "%"
        }
    }

    LockCard {
        width: parent.width
        height: root.height - gauges.height - 10

        Txt {
            x: 14
            y: 12
            text: "  " + Notifs.items.length + " notifications"
            color: Theme.textDim
            font.pixelSize: 11
        }

        Column {
            x: 10
            y: 40
            width: parent.width - 20
            spacing: 6

            Repeater {
                model: root.apps.slice(0, 6)

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: parent.width
                    height: 32
                    radius: 10
                    color: Theme.surface

                    Txt {
                        x: 10
                        width: parent.width - 60
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: row.modelData.app
                    }
                    Txt {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.count
                        color: Theme.accentText
                        font.bold: true
                    }
                }
            }
        }
    }
}
