import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services

// Settings: a card centred on the screen, like the island.
// Niri has no focus grab, so this is a full-screen transparent layer window
// (WlrLayer.Overlay) with the card on top: a click on the empty part, or Esc,
// closes it. (A FloatingWindow cannot do that: it has no "outside".)
// Other monitors get a transparent click-away window too (AwayWindow.qml, loaded
// from shell.qml), so a click ANYWHERE outside the card closes Settings.
// Loaded via LazyLoader in shell.qml; only the open page exists, 0 MB when closed.
PanelWindow {
    id: win

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "narcisus-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Opens on the monitor that has focus. Read once: the window must not hop
    // to another screen when focus moves while it is open.
    Component.onCompleted: {
        const ws = Niri.workspaces.find(w => w.is_focused);
        const out = ws?.output ?? "";
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (Quickshell.screens[i].name === out) {
                screen = Quickshell.screens[i];
                break;
            }
        }
        IslandState.settingsOutput = out;
    }

    Component.onDestruction: IslandState.settingsOutput = ""

    // Fade / settle-in of the card (0 -> 1, instant in battery mode).
    property real appear: 0
    NumberAnimation on appear {
        from: 0
        to: 1
        duration: Theme.animNormal
        easing.type: Easing.OutCubic
    }

    property int page: 0
    readonly property var pages: [
        { name: "Bar & Island",         icon: "", file: "BarPage.qml" },
        { name: "Performance", icon: "", file: "PerfPage.qml" },
        { name: "Control Centre", icon: "\uf1de", file: "ControlCentrePage.qml" },
        { name: "Launcher", icon: "\uf002", file: "LauncherPage.qml" },
        { name: "Desktop",     icon: "", file: "DesktopPage.qml" },
        { name: "Appearance", icon: "", file: "AppearancePage.qml" },
        { name: "Camera & Face", icon: "\uf030", file: "FacePage.qml" },
        { name: "Lock Screen", icon: "", file: "LockPage.qml" },
        { name: "Sleep & Lock", icon: "\uf186", file: "SleepPage.qml" }
    ]

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Prefs.windowOpen = false

        // The backdrop: any click outside the card closes Settings.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: Prefs.windowOpen = false
        }

        // The card is laid out in logical pixels and scaled as a whole (Theme.uiScale);
        // the backdrop above stays unscaled and covers the screen.
        Item {
            id: scaler
            width: parent.width / Theme.uiScale
            height: parent.height / Theme.uiScale
            scale: Theme.uiScale
            transformOrigin: Item.TopLeft

        ClippingRectangle {
            id: card

            // Never larger than the screen, whatever the scale (window = screen / uiScale).
            width: Math.min(Theme.settingsWidth, scaler.width - 2 * Theme.cardPadX)
            height: Math.min(Theme.settingsHeight, scaler.height - 2 * Theme.cardPadX)
            x: Theme.snap((scaler.width - width) / 2)
            y: Theme.snap((scaler.height - height) / 2)
            radius: Theme.islandRadius
            color: Theme.bg
            border.width: 1
            border.color: Theme.border
            opacity: win.appear
            scale: 0.96 + 0.04 * win.appear

            // Clicks on the card must not reach the backdrop.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

        // Sidebar
        Rectangle {
            id: side
            width: 170
            height: parent.height
            color: Theme.card

            Column {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4

                Txt {
                    text: "Narcisus"
                    font.pixelSize: 18
                    font.bold: true
                    leftPadding: 8
                    bottomPadding: 10
                }

                Repeater {
                    model: win.pages

                    delegate: Rectangle {
                        id: item
                        required property var modelData
                        required property int index
                        readonly property bool active: win.page === index

                        width: parent.width
                        height: 32
                        radius: 9
                        color: active ? Theme.accentBg : mouse.containsMouse ? Theme.surfaceHi : "transparent"

                        Row {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Txt { text: item.modelData.icon; color: item.active ? Theme.accentText : Theme.textDim }
                            Txt { text: item.modelData.name; color: item.active ? Theme.accentText : Theme.text }
                        }

                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.page = item.index
                        }
                    }
                }
            }
        }

        // Same header on every page: the sidebar's icon + name.
        PageHeader {
            id: head
            x: side.width + 18
            y: 18
            icon: win.pages[win.page].icon
            title: win.pages[win.page].name
        }

        Flickable {
            anchors.left: side.right
            anchors.right: parent.right
            anchors.top: head.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 18
            anchors.topMargin: Theme.sectionGap + 2
            contentHeight: loader.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Loader {
                id: loader
                width: parent.width
                source: win.pages[win.page].file
            }
        }
        }   // card
        }   // scaler
    }
}
