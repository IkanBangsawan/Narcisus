import QtQuick
import QtQuick.Effects
import Quickshell.Wayland
import qs.config

// One monitor. Every surface can take the password (the buffer is shared), so it
// works whichever output niri gives the keyboard to.
WlSessionLockSurface {
    id: surface

    required property LockContext context

    color: Theme.bg

    readonly property string wallpaper: context.wallpapers[screen?.name ?? ""] ?? ""

    Item {
        anchors.fill: parent

        // Decoded small on purpose: cheap, and it is blurred anyway.
        Image {
            id: wall
            anchors.fill: parent
            visible: Theme.lowPower
            source: surface.wallpaper === "" ? ""
                : "file://" + surface.wallpaper.split("/").map(encodeURIComponent).join("/")
            sourceSize.width: 640
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        Loader {
            anchors.fill: parent
            active: !Theme.lowPower && wall.status === Image.Ready
            sourceComponent: MultiEffect {
                source: wall
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 40
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.45
        }

        // Content is written in logical pixels and scaled as a whole; it also
        // shrinks to fit small screens.
        Item {
            id: stage
            readonly property bool wide: surface.width / Theme.uiScale >= panel.wideWidth + 40
            readonly property real fit: Math.min(1,
                surface.width / ((panel.width + 40) * Theme.uiScale),
                surface.height / ((panel.height + 40) * Theme.uiScale))

            anchors.centerIn: parent
            width: panel.width
            height: panel.height
            scale: Theme.uiScale * (fit > 0 ? fit : 1)
            opacity: 0

            states: State {
                name: "shown"
                when: !surface.context.unlocking && stage.ready
                PropertyChanges { stage.opacity: 1; slide.y: 0 }
            }
            transitions: Transition {
                NumberAnimation { properties: "opacity,y"; duration: Theme.animFast; easing.type: Easing.OutCubic }
            }

            property bool ready: false
            Component.onCompleted: ready = true
            transform: Translate { id: slide; y: 16 }

            LockPanel {
                id: panel
                context: surface.context
                wide: stage.wide
            }
        }
    }
}
