import QtQuick
import Quickshell
import qs.config
import qs.components
import qs.services

// Settings > Launcher. Three tabs, as in impasto:
//   Results   : order, rows, height, a live miniature, kept applications, web fallback
//   Sigils    : the prefix that switches the launcher's mode
//   Clipboard : the cliphist history feeder
// Everything is stored in Prefs (kept apps, sigils, ...). Launch counts are not
// settings: they live in ~/.config/narcisus/launcher-history.json.
//
// Inline components can't see this file's ids, so each gets what it needs as a property.
Item {
    id: root

    implicitHeight: body.height
    height: body.height

    property string tab: "results"

    // ── building blocks ──

    component Label: Txt {
        color: Theme.textDim
        font.bold: true
        font.letterSpacing: 1.2
        font.pixelSize: 11
        topPadding: 6
    }

    component Note: Txt {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.pixelSize: 11
    }

    // A card whose children are stacked rows.
    component Group: Rectangle {
        default property alias rows: col.data
        width: parent.width
        height: col.height
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        Column {
            id: col
            width: parent.width
        }
    }

    // One row of a Group: label (+ reading) on the left, control on the right.
    component SettingRow: Item {
        id: sr
        property string label
        property string reading
        property bool last: false
        default property alias control: holder.data
        width: parent.width
        height: Theme.rowHeight

        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - holder.width - 50
            spacing: 2

            Txt { text: sr.label; font.pixelSize: 13 }
            Txt {
                visible: sr.reading !== ""
                width: parent.width
                text: sr.reading
                elide: Text.ElideRight
                color: Theme.textDim
                font.pixelSize: 10
            }
        }
        Item {
            id: holder
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: childrenRect.width
            height: childrenRect.height
        }
        Rectangle {
            visible: !sr.last
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Theme.border
        }
    }

    // Pick one of a few options: [{ id, label }].
    component Segmented: Rectangle {
        id: seg
        property var options: []
        property string current
        signal selected(string id)

        implicitWidth: chips.implicitWidth + 4
        implicitHeight: 36
        radius: 10
        color: Theme.surface
        border.width: 1
        border.color: Theme.border

        Row {
            id: chips
            anchors.centerIn: parent

            Repeater {
                model: seg.options

                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool active: modelData.id === seg.current

                    width: 104
                    height: 32
                    radius: 8
                    color: active ? Theme.accent : chipMouse.containsMouse ? Theme.surfaceHi : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Txt {
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        font.pixelSize: 12
                        font.bold: chip.active
                        color: chip.active ? "#ffffff" : Theme.textDim
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.selected(chip.modelData.id)
                    }
                }
            }
        }
    }

    // ── live preview state ──
    // What the miniature would show for what is typed in its own field,
    // with the real index, order, kept apps and sigils.
    property string pq: ""
    onPqChanged: if (Launcher.modeFor(pq).id === "clipboard") Launcher.loadClipboard()
    readonly property var pAll: Launcher.search(pq)
    readonly property int pN: Prefs.launcherResults
    readonly property int pShown: Prefs.launcherFits ? Math.max(1, Math.min(pAll.length, pN)) : pN

    // Apps that can still be added to the kept list.
    readonly property var addMatches: addField.text.trim() === "" ? []
        : Launcher.rank(addField.text.trim().toLowerCase())
            .filter(a => !Launcher.isKept(a.id)).slice(0, 5)

    Column {
        id: body
        width: parent.width
        spacing: 12

        // The page title is drawn by SettingsWindow.

        // ── tabs ──
        Flow {
            width: parent.width
            spacing: 6

            Repeater {
                model: [
                    { id: "results", label: "Results" },
                    { id: "sigils", label: "Sigils" },
                    { id: "clipboard", label: "Clipboard" }
                ]

                delegate: Rectangle {
                    id: tabChip
                    required property var modelData
                    readonly property bool active: root.tab === modelData.id

                    width: 100
                    height: 30
                    radius: 15
                    color: active ? Theme.accentBg : tabMouse.containsMouse ? Theme.surfaceHi : Theme.surface
                    border.width: 1
                    border.color: active ? Theme.accent : Theme.border

                    Txt {
                        anchors.centerIn: parent
                        text: tabChip.modelData.label
                        color: tabChip.active ? Theme.accentText : Theme.textDim
                    }
                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = tabChip.modelData.id
                    }
                }
            }
        }

        // ════════════════ RESULTS ════════════════

        // ── live miniature ──
        Item {
            visible: root.tab === "results"
            width: parent.width
            height: miniCard.height + miniCaption.height + 8

            Rectangle {
                id: miniCard
                anchors.horizontalCenter: parent.horizontalCenter
                width: 320
                height: miniCol.height + 22
                radius: 16
                color: Theme.ground
                border.width: 1
                border.color: Theme.border

                Behavior on height { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                Column {
                    id: miniCol
                    x: 11
                    y: 11
                    width: parent.width - 22
                    spacing: 5

                    // The miniature's field: type to see what the launcher would show.
                    Item {
                        width: parent.width
                        height: 24

                        Txt {
                            id: miniIcon
                            anchors.verticalCenter: parent.verticalCenter
                            x: 4
                            text: Launcher.modeFor(root.pq).icon
                            font.pixelSize: 12
                            color: Theme.accentText
                        }
                        TextInput {
                            id: miniField
                            anchors.left: miniIcon.right
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true
                            font.family: Theme.font
                            font.pixelSize: 12
                            color: Theme.text
                            selectByMouse: true
                            onTextEdited: root.pq = text

                            Txt {
                                visible: miniField.text === ""
                                text: "Type here to try it…"
                                color: Theme.textDim
                                font: miniField.font
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                    Repeater {
                        model: root.pShown

                        delegate: Rectangle {
                            id: mrow
                            required property int index
                            readonly property var entry: root.pAll[index]

                            width: miniCol.width
                            height: 22
                            radius: 6
                            color: index === 0 ? Theme.surfaceHi : "transparent"

                            // An empty slot in the fixed box: a faint bar.
                            Rectangle {
                                visible: mrow.entry === undefined
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 50 + (mrow.index * 37) % 90
                                height: 4
                                radius: 2
                                color: Theme.textMuted
                                opacity: 0.5
                            }

                            Row {
                                visible: mrow.entry !== undefined
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Item {
                                    width: 14
                                    height: 14
                                    anchors.verticalCenter: parent.verticalCenter

                                    Image {
                                        anchors.fill: parent
                                        visible: mrow.entry?.kind === "app" && status === Image.Ready
                                        asynchronous: true
                                        sourceSize.width: 28
                                        sourceSize.height: 28
                                        source: mrow.entry?.kind === "app"
                                            ? Quickshell.iconPath(mrow.entry.icon, "application-x-executable") : ""
                                    }
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: Theme.surface
                                        visible: mrow.entry?.kind !== "app"
                                    }
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: miniCol.width - 62
                                    text: mrow.entry?.name ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: 11
                                }
                            }

                            Txt {
                                visible: mrow.entry?.kind === "app" && Launcher.isKept(mrow.entry.id)
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\uf005"
                                font.pixelSize: 9
                                color: Theme.warn
                            }
                        }
                    }
                }
            }

            Txt {
                id: miniCaption
                anchors.top: miniCard.bottom
                anchors.topMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                text: Prefs.launcherFits
                    ? "Grows and shrinks with the results, up to " + root.pN + " rows"
                    : "A fixed box of " + root.pN + " rows; the list scrolls"
                color: Theme.textMuted
                font.pixelSize: 10
            }
        }

        // ── the list ──
        Label { visible: root.tab === "results"; text: "THE LIST" }

        Group {
            visible: root.tab === "results"

            SettingRow {
                label: "Order"
                reading: Prefs.launcherOrder === "alpha"
                    ? "A to Z, nothing else"
                    : "By launches, older ones count less; kept apps lead"

                Segmented {
                    options: [{ id: "use", label: "By use" }, { id: "alpha", label: "Alphabetical" }]
                    current: Prefs.launcherOrder
                    onSelected: id => Prefs.launcherOrder = id
                }
            }
            SettingRow {
                label: "Results shown"
                reading: Prefs.launcherResults + " rows"

                StepBar {
                    width: 200
                    from: 4
                    to: 14
                    value: Prefs.launcherResults
                    onMoved: v => Prefs.launcherResults = Math.round(v)
                }
            }
            SettingRow {
                label: "As tall as the answer"
                reading: Prefs.launcherFits ? "Only as tall as it needs" : "A fixed box"
                last: true

                ToggleSwitch {
                    checked: Prefs.launcherFits
                    onToggled: v => Prefs.launcherFits = v
                }
            }
        }

        // ── kept applications ──
        Label { visible: root.tab === "results"; text: "KEPT APPLICATIONS" }
        Note {
            visible: root.tab === "results"
            text: "Kept apps lead an empty search until something else is launched more. "
                + "Order them with the arrows. In the launcher, Ctrl+P keeps or unkeeps the lit app."
        }

        Rectangle {
            visible: root.tab === "results"
            width: parent.width
            height: keptCol.height + 36
            radius: 16
            color: Theme.card
            border.width: 1
            border.color: Theme.border

            Column {
                id: keptCol
                x: 18
                y: 18
                width: parent.width - 36
                spacing: 12

                Flow {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: Launcher.kept

                        delegate: Rectangle {
                            id: keptChip
                            required property string modelData
                            required property int index
                            readonly property var app: Launcher.appById(modelData)

                            height: 30
                            width: chipRow.implicitWidth + 14
                            radius: 15
                            color: Theme.surface
                            border.width: 1
                            border.color: Theme.border

                            Row {
                                id: chipRow
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Image {
                                    width: 16
                                    height: 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    asynchronous: true
                                    sourceSize.width: 32
                                    sourceSize.height: 32
                                    source: Quickshell.iconPath(keptChip.app?.icon ?? "", "application-x-executable")
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: keptChip.app?.name ?? keptChip.modelData
                                    color: keptChip.app ? Theme.text : Theme.textDim
                                }
                                IconButton {
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "\uf104"
                                    opacity: keptChip.index > 0 ? 1 : 0.3
                                    onClicked: Launcher.moveKept(keptChip.modelData, -1)
                                }
                                IconButton {
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "\uf105"
                                    opacity: keptChip.index < Launcher.kept.length - 1 ? 1 : 0.3
                                    onClicked: Launcher.moveKept(keptChip.modelData, 1)
                                }
                                IconButton {
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "\uf00d"
                                    iconColor: Theme.bad
                                    onClicked: Launcher.removeKept(keptChip.modelData)
                                }
                            }
                        }
                    }

                    Txt {
                        visible: Launcher.kept.length === 0
                        height: 30
                        text: "Nothing kept yet."
                        color: Theme.textMuted
                        font.pixelSize: 11
                    }
                }

                SearchField {
                    id: addField
                    width: parent.width
                    placeholder: "Add an application…"
                    focus: false
                }

                Column {
                    visible: root.addMatches.length > 0
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: root.addMatches

                        delegate: Rectangle {
                            id: matchRow
                            required property var modelData

                            width: parent.width
                            height: 30
                            radius: 8
                            color: matchMouse.containsMouse ? Theme.surfaceHi : "transparent"

                            Row {
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Image {
                                    width: 18
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    asynchronous: true
                                    sourceSize.width: 36
                                    sourceSize.height: 36
                                    source: Quickshell.iconPath(matchRow.modelData.icon, "application-x-executable")
                                }
                                Txt { text: matchRow.modelData.name; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Txt {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Keep"
                                color: Theme.accentText
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: matchMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Launcher.addKept(matchRow.modelData.id);
                                    addField.text = "";
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── fallbacks ──
        Label { visible: root.tab === "results"; text: "FALLBACKS" }

        Group {
            visible: root.tab === "results"

            SettingRow {
                label: "Web search address"
                reading: "Under the apps. What you typed is added at the end, encoded."
                last: true

                SearchField {
                    id: urlField
                    width: 260
                    placeholder: Launcher.defaultSearchUrl
                    text: Prefs.launcherSearchUrl
                    focus: false

                    Connections {
                        target: urlField.input
                        function onEditingFinished() { Prefs.launcherSearchUrl = urlField.text.trim(); }
                    }
                }
            }
        }

        // ════════════════ SIGILS ════════════════

        Label { visible: root.tab === "sigils"; text: "SIGILS" }
        Note {
            visible: root.tab === "sigils"
            text: "Plain text searches applications; one character in front switches mode. "
                + "Click a box and type a new character. Letters, digits and spaces can't be sigils, "
                + "and two modes can't share one."
        }

        Group {
            visible: root.tab === "sigils"

            Repeater {
                model: Launcher.modes

                delegate: SettingRow {
                    label: modelData.label
                    reading: modelData.hint
                    last: modelData.id === "apps"

                    Rectangle {
                        implicitWidth: 40
                        implicitHeight: 30
                        radius: 8
                        color: Theme.surface
                        border.width: 1
                        border.color: sigilInput.activeFocus ? Theme.accent : Theme.border

                        Txt {
                            anchors.centerIn: parent
                            visible: modelData.id === "apps"
                            text: "abc"
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.accentText
                        }
                        TextInput {
                            id: sigilInput
                            anchors.fill: parent
                            visible: modelData.id !== "apps"
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            maximumLength: 1
                            selectByMouse: true
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.bold: true
                            color: Theme.accentText
                            text: modelData.prefix

                            // Select the old character so the new one replaces it
                            // (maximumLength is 1).
                            onActiveFocusChanged: if (activeFocus) selectAll()
                            onTextEdited: {
                                if (Launcher.accepts(modelData.id, text))
                                    Launcher.setSigil(modelData.id, text);
                            }
                            // A rejected character must not look accepted.
                            onEditingFinished: text = Qt.binding(() => modelData.prefix)
                        }
                    }
                }
            }
        }

        // ════════════════ CLIPBOARD ════════════════

        Label { visible: root.tab === "clipboard"; text: "CLIPBOARD HISTORY" }
        Note {
            visible: root.tab === "clipboard"
            text: "Everything copied, searchable from the launcher (Mod+V, or the "
                + Launcher.sigilOf("clipboard") + " sigil). Needs cliphist and wl-clipboard "
                + "(pacman -S cliphist wl-clipboard). Leave \"Keep a history\" off if niri already "
                + "starts a cliphist watcher; the launcher reads the same history either way."
        }

        Group {
            visible: root.tab === "clipboard"

            SettingRow {
                label: "Keep a history"
                reading: Prefs.clipboardWatch
                    ? "Watching: wl-paste → cliphist store"
                    : "Off: Narcisus starts no watcher"

                ToggleSwitch {
                    checked: Prefs.clipboardWatch
                    onToggled: v => Prefs.clipboardWatch = v
                }
            }
            SettingRow {
                label: "Entries kept"
                reading: Prefs.clipboardKeep + " entries (applies when the watcher next starts)"
                enabled: Prefs.clipboardWatch

                StepBar {
                    width: 200
                    from: 20
                    to: 500
                    step: 10
                    value: Prefs.clipboardKeep
                    onMoved: v => Prefs.clipboardKeep = Math.round(v)
                }
            }
            SettingRow {
                label: "Keep images"
                reading: Prefs.clipboardImages ? "Pictures as well as text" : "Text only"
                enabled: Prefs.clipboardWatch

                ToggleSwitch {
                    checked: Prefs.clipboardImages
                    onToggled: v => Prefs.clipboardImages = v
                }
            }
            SettingRow {
                label: "Clear the history"
                reading: "Runs cliphist wipe"
                last: true

                Button {
                    text: "Clear"
                    onClicked: Launcher.wipeClipboard()
                }
            }
        }
    }
}
