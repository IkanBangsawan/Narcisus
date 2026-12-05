import QtQuick
import qs.config
import qs.components
import qs.services

// Weather: current temperature, condition, hi/lo, and the next 4 slots (every 3 hours).
Card {
    id: root

    Component.onCompleted: Weather.refresh()

    Txt {
        anchors.centerIn: parent
        visible: !Weather.ready
        text: Weather.error ? "Weather unavailable" : "Loading weather…"
        color: Theme.textDim
    }

    Item {
        anchors.fill: parent
        anchors.margins: 12
        visible: Weather.ready

        Row {
            id: top
            spacing: 10

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.icon(Weather.code, Weather.isDay)
                font.pixelSize: 30
                color: Theme.accentText
            }

            Column {
                Txt {
                    text: Math.round(Weather.temp) + "°"
                    font.pixelSize: 24
                    font.bold: true
                }
                Txt {
                    text: Weather.describe(Weather.code) + " · feels " + Math.round(Weather.feels) + "°"
                    font.pixelSize: 10
                    color: Theme.textDim
                }
            }
        }

        Txt {
            anchors.right: parent.right
            anchors.top: parent.top
            text: Math.round(Weather.hi) + "° / " + Math.round(Weather.lo) + "°"
            font.pixelSize: 10
            color: Theme.textDim
        }

        Txt {
            anchors.top: top.bottom
            anchors.topMargin: 2
            text: "\uf041 " + Weather.place + " · "
                + Math.max(0, Math.round((Date.now() - Weather.fetchedAt) / 60000)) + " min ago"
            font.pixelSize: 9
            color: Theme.textDim
        }

        Row {
            anchors.bottom: parent.bottom
            width: parent.width

            Repeater {
                model: Weather.hourly

                delegate: Column {
                    required property var modelData
                    width: parent.width / 4
                    spacing: 2

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.time
                        font.pixelSize: 9
                        color: Theme.textDim
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Weather.icon(modelData.code)
                        font.pixelSize: 13
                        color: Theme.textDim
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.temp + "°"
                        font.pixelSize: 11
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.rain + "%"
                        font.pixelSize: 9
                        color: Theme.accentText
                    }
                }
            }
        }
    }
}
