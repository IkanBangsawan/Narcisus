import QtQuick
import qs.config
import qs.components
import qs.services

// Weather location and pet style.
Column {
    id: root

    spacing: Theme.sectionGap

    SectionTitle { text: "Weather" }

    Row {
        spacing: 8

        Rectangle {
            width: root.width - 90
            height: Theme.controlHeight
            radius: 9
            color: Theme.surface
            border.width: 1
            border.color: city.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: city
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                color: Theme.text
                clip: true
                text: Prefs.weatherPlace
                onAccepted: Weather.setLocation(text)
            }
        }

        Button {
            text: "Search"
            primary: true
            onClicked: Weather.setLocation(city.text)
        }
    }

    Txt {
        text: Weather.locationStatus || ("Current: " + Prefs.weatherPlace)
        color: Theme.textDim
        font.pixelSize: Theme.fontSmall
    }

    SectionTitle { text: "Pet style"; topPadding: 6 }

    Row {
        spacing: 8

        Repeater {
            model: Object.keys(Prefs.petStyles)

            delegate: Rectangle {
                id: opt
                required property string modelData
                readonly property bool active: Prefs.petStyle === modelData

                width: (root.width - 24) / 4
                height: 110
                radius: 12
                color: active ? Theme.accentBg : Theme.card
                border.width: 1
                border.color: active ? Theme.accent : Theme.border

                PetFace {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -2
                    style: opt.modelData
                    scale: 0.8
                }

                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    text: Prefs.petStyles[opt.modelData]
                    color: opt.active ? Theme.accentText : Theme.text
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Prefs.petStyle = opt.modelData
                }
            }
        }
    }
}
