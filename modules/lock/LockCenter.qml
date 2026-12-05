import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services
import qs.modules.bar

// Clock, date, avatar, password pill and a short status line.
Item {
    id: root

    required property LockContext context

    readonly property string user: Quickshell.env("USER") ?? ""
    readonly property bool checking: context.status === "checking"
    readonly property bool wrong: context.status === "error"

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 22
        width: parent.width
        spacing: 6

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            font.pixelSize: 76
            font.bold: true
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
            font.pixelSize: 15
            color: Theme.accentText
        }

        Item { width: 1; height: 20 }

        // Avatar: ~/.face if present, otherwise the initial.
        ClippingRectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 128
            height: 128
            radius: 64
            color: Theme.accentBg

            Txt {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: root.user.charAt(0).toUpperCase()
                font.pixelSize: 52
                font.bold: true
                color: Theme.accentText
            }
            Image {
                id: face
                anchors.fill: parent
                source: "file://" + Quickshell.env("HOME") + "/.face"
                sourceSize.width: 256
                sourceSize.height: 256
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        Item { width: 1; height: 4 }

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.user
            font.pixelSize: 15
            font.bold: true
        }

        Item { width: 1; height: 8 }

        // Password pill
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 280
            height: 44

            Rectangle {
                id: pill
                width: parent.width
                height: parent.height
                radius: height / 2
                color: Theme.surface
                border.width: 1
                border.color: root.wrong ? Theme.bad : root.checking ? Theme.accent : Theme.surfaceHi

                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                Txt {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: ""
                    color: root.wrong ? Theme.bad : Theme.textDim
                }

                // Holds the keyboard; what you see is the PasswordChars below.
                TextInput {
                    id: input
                    width: 1
                    height: 1
                    opacity: 0
                    focus: true
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    readOnly: root.checking || root.context.unlocking

                    onTextChanged: if (root.context.buffer !== text) root.context.buffer = text
                    onAccepted: root.context.buffer === "" ? root.context.scanFace() : root.context.submit()
                    Keys.onEscapePressed: text = ""

                    Component.onCompleted: {
                        text = root.context.buffer;
                        forceActiveFocus();
                    }

                    Connections {
                        target: root.context
                        function onBufferChanged() {
                            if (input.text !== root.context.buffer) input.text = root.context.buffer;
                        }
                    }
                }

                Txt {
                    anchors.centerIn: parent
                    visible: root.context.buffer === ""
                    text: root.checking ? "Checking…"
                        : root.context.faceState === "scanning" ? "Looking for your face…"
                        : "Enter your password"
                    color: Theme.textDim
                }

                // Style: Settings > Lock Screen > Password Characters.
                PasswordChars {
                    anchors.centerIn: parent
                    width: 160
                    count: root.context.buffer.length
                    style: Prefs.lockCharStyle
                    color: root.checking ? Theme.accentText : Theme.text
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: input.forceActiveFocus()
                }

                // Face scan state, right of the lock glyph. After the MouseArea so it gets its own clicks.
                LockFace {
                    context: root.context
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                }

                IconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    icon: ""
                    onClicked: {
                        input.forceActiveFocus();
                        root.context.submit();
                    }
                }
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: pill; property: "x"; to: -12; duration: 50 }
                NumberAnimation { target: pill; property: "x"; to: 10; duration: 60 }
                NumberAnimation { target: pill; property: "x"; to: -7; duration: 60 }
                NumberAnimation { target: pill; property: "x"; to: 4; duration: 60 }
                NumberAnimation { target: pill; property: "x"; to: 0; duration: 50 }
            }

            Connections {
                target: root.context
                function onFailed() { shake.restart(); }
            }
        }

        Txt {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.context.message
            color: Theme.bad
            font.pixelSize: 11
        }
    }

    // Network, keyboard layout, battery
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        spacing: 18

        Row {
            spacing: 6
            Txt {
                text: Network.type === "wifi" ? ""
                    : Network.type === "ethernet" ? "" : ""
                color: Theme.textDim
            }
            Txt {
                width: Math.min(implicitWidth, 130)
                elide: Text.ElideRight
                text: Network.type === "wifi" ? Network.name
                    : Network.type === "ethernet" ? "Ethernet" : "Offline"
                color: Theme.textDim
            }
        }

        Row {
            visible: Niri.keyboardLayout !== ""
            spacing: 6
            Txt { text: ""; color: Theme.textDim }
            Txt { text: Niri.keyboardLayout; color: Theme.textDim }
        }

        Battery {}
    }
}
