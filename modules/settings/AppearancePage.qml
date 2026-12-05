import QtQuick
import Qt.labs.folderlistmodel
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services

// Interface scale. Presets, a fine slider (5% steps) and a reset.
// The slider applies on release: resizing the windows while dragging would
// make the handle jump under the pointer.
Column {
    id: root

    spacing: Theme.sectionGap

    readonly property var presets: [0.85, 1.0, 1.15, 1.25]
    readonly property real lo: Theme.uiMin
    readonly property real hi: Theme.uiMax

    // Value shown while dragging (null = show the saved one).
    property var pending: null
    readonly property real shown: pending !== null ? pending : Theme.uiScale

    function snap(v) {
        return Math.max(lo, Math.min(hi, Math.round(v * 20) / 20));
    }
    function apply(v) {
        Prefs.uiScale = snap(v);
        pending = null;
    }

    // ── Colours ──

    SectionTitle { text: "Colours" }

    Txt {
        width: parent.width
        text: "Adaptive takes the shell colours from the wallpaper (matugen, pywal or the built-in extractor). The other themes are fixed."
        color: Theme.textDim
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    component ThemeTile: Rectangle {
        id: tt

        property string themeId: ""
        property string label: ""
        readonly property var pal: ShellPalette.resolve(themeId)
        readonly property bool active: Prefs.themeMode === themeId

        width: 112
        height: 76
        radius: 12
        color: pal.bg
        border.width: active ? 2 : 1
        border.color: active ? Theme.accent : Theme.border

        Row {
            x: 10
            y: 10
            spacing: 5

            Repeater {
                model: [tt.pal.surfaceHi, tt.pal.accent, tt.pal.text]

                delegate: Rectangle {
                    required property color modelData
                    width: 18
                    height: 18
                    radius: 9
                    color: modelData
                }
            }
        }

        Txt {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            elide: Text.ElideRight
            font.pixelSize: 11
            text: tt.label
            color: tt.pal.text
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: ShellPalette.useTheme(tt.themeId)
        }
    }

    Flow {
        width: root.width
        spacing: 8

        Repeater {
            model: ShellPalette.order

            delegate: ThemeTile {
                required property var modelData
                themeId: modelData.id
                label: modelData.name
            }
        }
    }

    Txt {
        visible: ShellPalette.adaptive && ShellPalette.source !== ""
        text: "Palette made by: " + ShellPalette.source
        color: Theme.textDim
        font.pixelSize: 11
    }

    Txt {
        visible: ShellPalette.failed
        width: parent.width
        text: "Could not make a palette. Install matugen (yay -S matugen-bin) or pywal (sudo pacman -S python-pywal), or ImageMagick (sudo pacman -S imagemagick) for the built-in one."
        color: Theme.warn
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    // ── Wallpaper ──

    SectionTitle { text: "Wallpaper" }

    Txt {
        width: parent.width
        text: "Changes the wallpaper and, in Adaptive mode, the shell colours with it. Pictures from ~/.config/walls."
        color: Theme.textDim
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    Button {
        text: "Random wallpaper"
        icon: "\uf074"
        onClicked: SysState.randomWallpaper()
    }

    // Scanned only while this page exists (the Settings page is a Loader).
    FolderListModel {
        id: walls
        folder: "file://" + ShellPalette.wallDir
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]
        caseSensitive: false
        showDirs: false
        sortField: FolderListModel.Name
    }

    Flow {
        width: root.width
        spacing: 8

        Repeater {
            model: walls

            delegate: ClippingRectangle {
                id: wt
                required property string filePath
                required property url fileUrl
                readonly property bool active: SysState.wallpaper === filePath

                width: 112
                height: 66
                radius: 10
                color: Theme.card
                border.width: active ? 2 : 1
                border.color: active ? Theme.accent : Theme.border

                Image {
                    anchors.fill: parent
                    source: wt.fileUrl
                    sourceSize.width: 224
                    sourceSize.height: 132
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: SysState.setWallpaper(wt.filePath)
                }
            }
        }
    }

    Item { width: 1; height: 6 }

    SectionTitle { text: "Interface scale" }

    Txt {
        width: parent.width
        text: "Scales the bar, island and this window together. Saved across restarts."
        color: Theme.textDim
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    Row {
        spacing: 8

        Repeater {
            model: root.presets

            delegate: Button {
                required property real modelData
                text: Math.round(modelData * 100) + "%"
                primary: Math.abs(Theme.uiScale - modelData) < 0.005
                onClicked: root.apply(modelData)
            }
        }
    }

    // Slider
    Item {
        width: root.width
        height: 34

        Rectangle {
            id: track
            x: 0
            width: parent.width - 64
            height: 6
            radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.surfaceHi

            Rectangle {
                width: parent.width * (root.shown - root.lo) / (root.hi - root.lo)
                height: parent.height
                radius: 3
                color: Theme.accentSoft
            }

            Rectangle {
                id: knob
                width: 16
                height: 16
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                x: parent.width * (root.shown - root.lo) / (root.hi - root.lo) - width / 2
                color: Theme.accent
            }

            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -12
                anchors.bottomMargin: -12
                cursorShape: Qt.PointingHandCursor

                function at(mx) {
                    const t = Math.max(0, Math.min(1, mx / track.width));
                    root.pending = root.snap(root.lo + t * (root.hi - root.lo));
                }
                onPressed: mouse => at(mouse.x)
                onPositionChanged: mouse => { if (pressed) at(mouse.x); }
                onReleased: if (root.pending !== null) root.apply(root.pending)
                onCanceled: root.pending = null
            }
        }

        Txt {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.shown * 100) + "%"
            font.bold: true
        }
    }

    Button {
        text: "Reset to 100%"
        onClicked: root.apply(1.0)
    }

    // ── Greeting ──

    // Makes ~/.config/narcisus/gifs/ and draws the built-in scenes if missing.
    // SysState.refresh() reads the current wallpaper (marks it in the picker).
    Component.onCompleted: { Greeting.ensure(); SysState.refresh(); }

    Item { width: 1; height: 6 }

    SectionTitle { text: "Greeting" }

    Txt {
        width: parent.width
        text: "The scene shown by the dashboard's Greeting block. Put your own .gif files in ~/.config/narcisus/gifs/ and they appear here."
        color: Theme.textDim
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    Txt {
        visible: Greeting.drawing
        text: "Drawing the scenes…"
        color: Theme.textDim
        font.pixelSize: 11
    }

    Txt {
        visible: Greeting.failed
        width: parent.width
        text: "Could not draw the built-in scenes. They need python3 and ImageMagick (pacman -S imagemagick)."
        color: Theme.warn
        font.pixelSize: 11
        wrapMode: Text.WordWrap
    }

    // Scanned only while this page exists (the Settings page is a Loader).
    FolderListModel {
        id: gifs
        folder: Greeting.ready ? "file://" + Greeting.gifDir : ""
        nameFilters: ["*.gif", "*.GIF"]
        caseSensitive: false
        showDirs: false
        sortField: FolderListModel.Name
    }

    component SceneTile: Rectangle {
        id: tile

        property string sceneId: ""
        property string label: ""
        readonly property bool active: Prefs.greetingScene === sceneId

        width: 118
        height: 156
        radius: 12
        color: active ? Theme.accentBg : Theme.card
        border.width: 1
        border.color: active ? Theme.accent : Theme.border

        GreetingScene {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: 108
            height: 120
            scene: tile.sceneId
        }

        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.label
            color: tile.active ? Theme.accentText : Theme.text
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Prefs.greetingScene = tile.sceneId
        }
    }

    Flow {
        width: root.width
        spacing: 8

        Repeater {
            model: Greeting.scenes

            delegate: SceneTile {
                required property var modelData
                sceneId: modelData.id
                label: modelData.label
            }
        }

        // Own gifs: one card per file found.
        Repeater {
            model: gifs

            delegate: SceneTile {
                required property string fileName
                required property string fileBaseName
                sceneId: "gif:" + fileName
                label: fileBaseName
            }
        }
    }
}
