import QtQuick
import qs.config
import qs.components
import qs.services

// Dashboard block: the greeting scene chosen in Settings > Appearance > Greeting.
// Built-in scenes are drawn at a whole number of screen pixels per source
// pixel (54 x 60), so they stay crisp; an own gif is fitted into the block.
// The block only exists while the dashboard is open (Island.qml's LazyLoader).
Rectangle {
    id: root

    radius: 16
    color: Theme.card
    border.width: 1
    border.color: Theme.border
    clip: true

    readonly property bool gif: Prefs.greetingScene.startsWith("gif:")
    readonly property int k: Math.max(1, Math.floor(Math.min((width - 16) / 54, (height - 16) / 60)))

    // A fresh machine has no scenes yet; this draws them (no-op afterwards).
    Component.onCompleted: Greeting.ensure()

    GreetingScene {
        anchors.centerIn: parent
        scene: Prefs.greetingScene
        width: root.gif ? root.width - 16 : 54 * root.k
        height: root.gif ? root.height - 16 : 60 * root.k
    }
}
