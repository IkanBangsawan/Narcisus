import QtQuick
import qs.services

// One greeting scene, animated: a built-in id, "random", or "gif:<file name>".
// Plays only while it is visible, and a page that is not loaded costs nothing.
// smooth: false = nearest-neighbour, so pixel art stays sharp.
Item {
    id: root

    property string scene: "lava"
    property bool active: true   // lets a parent pause it as well

    readonly property bool isGif: scene.startsWith("gif:")

    // · the built-in scenes are 54 x 60 pixels, 2 screen pixels each by default
    implicitWidth: 108
    implicitHeight: 120

    // "random" shows each scene for a while.
    property int pass: 0
    readonly property string drawn: scene === "random"
        ? Greeting.pool[pass % Greeting.pool.length] : scene

    AnimatedImage {
        anchors.fill: parent
        source: root.isGif ? Greeting.gifUrl(root.scene.slice(4)) : Greeting.sceneUrl(root.drawn)
        fillMode: Image.PreserveAspectFit
        smooth: false
        cache: false
        asynchronous: true
        playing: root.visible && root.active
    }

    // Not a Theme.anim* token: those go to 0 in battery mode.
    Timer {
        running: root.scene === "random" && root.visible && root.active
        interval: 2400
        repeat: true
        onTriggered: root.pass += 1
    }
}
