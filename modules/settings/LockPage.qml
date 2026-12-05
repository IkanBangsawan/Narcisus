pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.components
import qs.services

// Lock screen look. Password Characters: pick a mask style, try it below.
Column {
    id: root

    spacing: Theme.sectionGap

    SectionTitle { text: "Password Characters" }
    Txt {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.pixelSize: 11
        text: "How hidden characters look on the lock screen. Used the next time the screen locks."
    }

    // ── live preview ──
    Rectangle {
        id: preview

        // Only a number: keys pressed here are counted, their text is never kept.
        property int count: 0
        property int target: 0

        function replay() {
            count = 0;
            target = 8;
            typing.restart();
        }

        width: parent.width
        height: 104
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: activeFocus ? Theme.accent : Theme.border

        Component.onCompleted: replay()

        // Types the sample, then stops: nothing runs while the page is idle.
        Timer {
            id: typing
            interval: 110
            repeat: true
            onTriggered: {
                if (preview.count < preview.target) preview.count++;
                else stop();
            }
        }

        Connections {
            target: Prefs
            function onLockCharStyleChanged() { preview.replay(); }
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) return;   // still closes Settings
            if (event.key === Qt.Key_Backspace) {
                typing.stop();
                count = Math.max(0, count - 1);
                event.accepted = true;
            } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
                typing.stop();
                count = Math.min(12, count + 1);
                event.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: preview.forceActiveFocus()
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            width: 280
            height: 44
            radius: height / 2
            color: Theme.surface
            border.width: 1
            border.color: Theme.surfaceHi

            Txt {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                text: ""
                color: Theme.textDim
            }

            PasswordChars {
                anchors.centerIn: parent
                width: 160
                count: preview.count
                style: Prefs.lockCharStyle
            }

            // replay the sample
            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                icon: ""
                onClicked: preview.replay()
            }
        }

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 74
            text: preview.activeFocus ? "Type or press Backspace (not your real password)"
                : "Click to try typing"
            color: Theme.textDim
            font.pixelSize: 10
        }
    }

    // ── styles ──
    Grid {
        width: parent.width
        columns: 2
        spacing: 8

        Repeater {
            model: Prefs.lockCharStyles

            delegate: Rectangle {
                id: opt

                required property var modelData
                readonly property bool active: Prefs.lockCharStyle === modelData.id

                width: (root.width - 8) / 2
                height: 84
                radius: 12
                color: active ? Theme.accentBg : mouse.containsMouse ? Theme.surfaceHi : Theme.card
                border.width: 1
                border.color: active ? Theme.accent : Theme.border

                Column {
                    x: 12
                    width: parent.width - 24
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    PasswordChars {
                        count: 5
                        slots: 5
                        seed: 0
                        style: opt.modelData.id
                        color: opt.active ? Theme.accentText : Theme.text
                    }
                    Txt { text: opt.modelData.name; font.bold: true }
                    Txt {
                        width: parent.width
                        text: opt.modelData.info
                        color: Theme.textDim
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const same = opt.active;
                        Prefs.lockCharStyle = opt.modelData.id;
                        if (same) preview.replay();
                    }
                }
            }
        }
    }
}
