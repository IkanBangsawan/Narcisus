import QtQuick
import qs.config
import qs.components
import qs.services

// Bar & Island. A shape option is drawn as the thing it changes.
Column {
    id: root

    spacing: Theme.sectionGap

    property int tab: 0
    property string selected: ""

    readonly property var hidden: Object.keys(Prefs.moduleNames)
        .filter(m => !Prefs.barLeft.includes(m) && !Prefs.barRight.includes(m))

    // A titled row of picture options writing one value in Prefs.
    component Choice: Column {
        id: choice

        property string title
        property string info
        property string key                 // property name in Prefs
        property var options: []            // [{ id, name }]
        property string current: Prefs[key]

        spacing: 6

        SectionTitle { text: choice.title }
        Txt { text: choice.info; color: Theme.textDim; font.pixelSize: 11 }

        Row {
            spacing: 8

            Repeater {
                model: choice.options

                delegate: Rectangle {
                    id: opt
                    required property var modelData
                    readonly property bool active: choice.current === modelData.id
                    // What the miniature shows: this option, other values as saved.
                    readonly property string style: choice.key === "barStyle" ? modelData.id : Prefs.barStyle
                    readonly property bool notch: (choice.key === "notch" ? modelData.id : Prefs.barStyle) === "notch"
                    readonly property bool glass: choice.key === "ground" && modelData.id === "glass"
                    readonly property bool bare: choice.key === "sides" && modelData.id === "wallpaper"
                    readonly property bool edges: style === "spread" || style === "classic" || style === "bezel"

                    width: (choice.width - 8 * (choice.options.length - 1)) / choice.options.length
                    height: 82
                    radius: 12
                    color: active ? Theme.accentBg : Theme.card
                    border.width: 1
                    border.color: active ? Theme.accent : Theme.border

                    // Miniature screen
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 10
                        width: 100
                        height: 40
                        radius: 6
                        color: opt.glass ? "#5a4a78" : "#000000"
                        border.width: 1
                        border.color: Theme.surfaceHi

                        Rectangle {
                            visible: opt.style === "island" || opt.style === "classic"
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 3
                            width: opt.style === "classic" ? 94 : 72
                            height: 12
                            radius: 6
                            color: Theme.surfaceHi
                        }
                        Rectangle {
                            x: opt.edges ? 6 : 22
                            y: 6
                            width: 18; height: 6; radius: 3
                            color: opt.bare ? "transparent" : Theme.textMuted
                            border.width: opt.bare ? 1 : 0
                            border.color: Theme.textMuted
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: opt.notch ? 0 : 5
                            width: 22
                            height: opt.notch ? 12 : 8
                            radius: 4
                            topLeftRadius: opt.notch ? 0 : 4
                            topRightRadius: opt.notch ? 0 : 4
                            color: Theme.accent
                        }
                        Rectangle {
                            x: opt.edges ? 76 : 64
                            y: 6
                            width: 18; height: 6; radius: 3
                            color: opt.bare ? "transparent" : Theme.textMuted
                            border.width: opt.bare ? 1 : 0
                            border.color: Theme.textMuted
                        }
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8
                        text: opt.modelData.name
                        color: opt.active ? Theme.accentText : Theme.text
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Prefs[choice.key] = opt.modelData.id
                    }
                }
            }
        }
    }

    // The page title is drawn by SettingsWindow.
    Flow {
        width: parent.width
        spacing: 6

        Repeater {
            model: ["The island", "The bar", "Workspaces", "Notifications"]

            delegate: Button {
                required property string modelData
                required property int index
                text: modelData
                primary: root.tab === index
                onClicked: {
                    root.tab = index;
                    if (index === 3) SysState.refresh();
                }
            }
        }
    }

    // The island
    Column {
        visible: root.tab === 0
        width: parent.width
        spacing: 16

        Choice {
            width: parent.width
            title: "Style"
            info: "Where the workspaces, island and modules sit."
            key: "barStyle"
            options: [
                { id: "grouped", name: "Grouped" }, { id: "spread", name: "Spread" },
                { id: "island", name: "One island" }, { id: "classic", name: "Full bar" }
            ]
        }
        Choice {
            width: parent.width
            title: "Island"
            info: "Floating, or cut into the top edge."
            key: "islandShape"
            options: [{ id: "floating", name: "Floating" }, { id: "notch", name: "Notch" }]
        }
        Choice {
            width: parent.width
            title: "Ground"
            info: "Solid black, or see-through."
            key: "ground"
            options: [{ id: "classic", name: "Classic" }, { id: "glass", name: "Glass" }]
        }
        Choice {
            width: parent.width
            title: "Sides"
            info: "Used by Grouped and Spread."
            key: "sides"
            options: [{ id: "capsules", name: "In capsules" }, { id: "wallpaper", name: "On the wallpaper" }]
        }
    }

    // The bar
    Column {
        visible: root.tab === 1
        width: parent.width
        spacing: 10

        Txt {
            text: "Click a module, then move it. The clock always stays in the center."
            color: Theme.textDim
            font.pixelSize: 11
        }

        Repeater {
            model: [
                { name: "Left",   zone: "left" },
                { name: "Right",  zone: "right" },
                { name: "Hidden", zone: "hidden" }
            ]

            delegate: Row {
                id: zoneRow
                required property var modelData
                spacing: 10

                Txt {
                    width: 50
                    height: 30
                    text: zoneRow.modelData.name
                    color: Theme.textDim
                }

                Flow {
                    width: root.width - 60
                    spacing: 6

                    Repeater {
                        model: zoneRow.modelData.zone === "left" ? Prefs.barLeft
                            : zoneRow.modelData.zone === "right" ? Prefs.barRight : root.hidden

                        delegate: Button {
                            required property string modelData
                            text: Prefs.moduleNames[modelData] ?? modelData
                            primary: root.selected === modelData
                            onClicked: root.selected = modelData
                        }
                    }
                }
            }
        }

        Flow {
            width: parent.width
            spacing: 6

            Button { text: "Earlier"; enabled: root.selected !== ""; onClicked: Prefs.shift(root.selected, -1) }
            Button { text: "Later"; enabled: root.selected !== ""; onClicked: Prefs.shift(root.selected, 1) }
            Button { text: "To left"; enabled: root.selected !== ""; onClicked: Prefs.place(root.selected, "left") }
            Button { text: "To right"; enabled: root.selected !== ""; onClicked: Prefs.place(root.selected, "right") }
            Button { text: "Hide"; enabled: root.selected !== ""; onClicked: Prefs.place(root.selected, "hidden") }
        }

        Button {
            text: "Reset layout"
            onClicked: Prefs.resetBar()
        }
    }

    // Workspaces
    Column {
        visible: root.tab === 2
        width: parent.width
        spacing: 8

        SectionTitle { text: "Workspace marks" }

        Row {
            spacing: 6

            Button { text: "Dots"; primary: Prefs.wsStyle === "dots"; onClicked: Prefs.wsStyle = "dots" }
            Button { text: "Numbers"; primary: Prefs.wsStyle === "numbers"; onClicked: Prefs.wsStyle = "numbers" }
        }
    }

    // Notifications (mako)
    Column {
        visible: root.tab === 3
        width: parent.width
        spacing: 8

        SectionTitle { text: "Do not disturb" }
        Txt {
            text: "Needs a [mode=do-not-disturb] section with invisible=1 in mako's config."
            color: Theme.textDim
            font.pixelSize: 11
        }
        Button {
            text: SysState.dnd ? "On" : "Off"
            primary: SysState.dnd
            onClicked: SysState.toggleDnd()
        }
    }
}
