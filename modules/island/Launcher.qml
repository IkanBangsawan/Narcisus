import QtQuick
import Quickshell
import qs.config
import qs.components
import qs.services

// Launcher face of the island (Mod+A / `ipc call launcher toggle`).
//   plain text : applications, ranked By use (frecency) or Alphabetical
//   = > ' ;    : calculator, desk (Narcisus' own panels), windows, clipboard
//                (the sigils are set in Settings > Launcher > Sigils)
// Height: "As tall as the answer" sizes the card to the results (up to
// Results shown rows); off, the box is fixed at that many rows and scrolls.
// The island card follows this item's size with its own springs.
//
// Keys: Up/Down move, Enter runs, Esc clears the field then closes,
//       Ctrl+P keeps / unkeeps the lit app, Shift+Delete forgets a clipboard entry.
// Loaded by Island.qml only in "launcher" mode: 0 MB otherwise.
FocusScope {
    id: root

    readonly property int rowH: 44
    readonly property int rowGap: 2
    readonly property int fieldH: 34
    readonly property int gap: 12

    readonly property var results: Launcher.results
    readonly property var mode: Launcher.modeFor(Launcher.query)
    readonly property string modeId: mode.id

    readonly property int rowsShown: Math.max(1, Math.min(results.length, Prefs.launcherResults))
    readonly property int listRows: Prefs.launcherFits ? rowsShown : Prefs.launcherResults
    readonly property int listH: listRows * rowH + (listRows - 1) * rowGap

    width: 560
    height: fieldH + 2 * gap + 1 + listH
    focus: true

    // The clipboard list is read when that mode comes on screen.
    onModeIdChanged: if (modeId === "clipboard") Launcher.loadClipboard()

    Component.onCompleted: {
        field.forceActiveFocus();
        if (modeId === "clipboard") Launcher.loadClipboard();
    }
    // Cleared on the way out, so the next opening starts empty.
    Component.onDestruction: Launcher.query = ""

    function move(d) {
        const n = results.length;
        if (n === 0) return;
        list.currentIndex = (list.currentIndex + d + n) % n;
        list.positionViewAtIndex(list.currentIndex, ListView.Contain);
    }

    // A mode row switches the field to that sigil and stays open; everything
    // else is run by the service, which says whether to close.
    function run(entry) {
        if (!entry) return;
        if (entry.kind === "mode") {
            Launcher.query = entry.sigil;
            field.forceActiveFocus();
            return;
        }
        if (Launcher.activate(entry)) IslandState.closeRequested();
    }

    // ── field ──
    Item {
        id: fieldRow
        width: parent.width
        height: root.fieldH

        Txt {
            id: modeIcon
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            text: root.mode.icon
            font.pixelSize: 17
            color: Theme.accentText
        }

        TextInput {
            id: field
            anchors.left: modeIcon.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            focus: true
            clip: true
            text: Launcher.query
            font.family: Theme.font
            font.pixelSize: 16
            color: Theme.text
            selectByMouse: true
            selectionColor: Theme.accent
            selectedTextColor: "#ffffff"

            onTextEdited: Launcher.query = text
            Keys.onReturnPressed: root.run(root.results[list.currentIndex])
            Keys.onEnterPressed: root.run(root.results[list.currentIndex])
            Keys.onUpPressed: root.move(-1)
            Keys.onDownPressed: root.move(1)

            // Clears the text first; with nothing typed Esc goes up to the
            // island (back one level / close).
            Keys.onEscapePressed: e => {
                if (field.text !== "") Launcher.query = "";
                else e.accepted = false;
            }

            Keys.onPressed: e => {
                const entry = root.results[list.currentIndex];
                if ((e.modifiers & Qt.ControlModifier) && e.key === Qt.Key_P) {
                    if (entry && entry.kind === "app") Launcher.toggleKept(entry.id);
                    e.accepted = true;
                } else if ((e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_Delete) {
                    if (entry && entry.kind === "clip") Launcher.forgetClip(entry);
                    e.accepted = true;
                }
            }

            // The query can be set from outside (keybind with a sigil).
            Connections {
                target: Launcher
                function onQueryChanged() {
                    if (field.text !== Launcher.query) field.text = Launcher.query;
                }
            }

            Txt {
                visible: field.text === ""
                text: "Search apps…"
                color: Theme.textDim
                font: field.font
            }
        }
    }

    Rectangle {
        y: root.fieldH + root.gap
        width: parent.width
        height: 1
        color: Theme.border
    }

    // Explicit empty state (in a sigil mode usually only the sigil is typed).
    Txt {
        visible: root.results.length === 0
        y: root.fieldH + 2 * root.gap + 1 + 12
        x: 4
        width: parent.width - 8
        wrapMode: Text.WordWrap
        text: root.mode.empty
        color: Theme.textDim
        font.pixelSize: 12
    }

    // ── results ──
    ListView {
        id: list
        y: root.fieldH + 2 * root.gap + 1
        width: parent.width
        height: root.listH
        clip: true
        spacing: root.rowGap
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: 0

        model: ScriptModel {
            values: root.results
            // Back to the top when the rows change; something is always lit,
            // so Enter always runs a result.
            onValuesChanged: {
                list.currentIndex = 0;
                list.positionViewAtBeginning();
            }
        }

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property bool selected: ListView.view.currentIndex === index
            readonly property bool isApp: modelData.kind === "app"

            width: ListView.view.width
            height: root.rowH
            radius: 10
            color: selected ? Theme.surfaceHi : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            // Apps get their themed icon; every other kind a glyph on a disc.
            Item {
                id: badge
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26

                Image {
                    id: appIcon
                    anchors.fill: parent
                    visible: row.isApp && status === Image.Ready
                    asynchronous: true
                    sourceSize.width: 52
                    sourceSize.height: 52
                    source: row.isApp ? Quickshell.iconPath(row.modelData.icon, "application-x-executable") : ""
                }
                Rectangle {
                    anchors.fill: parent
                    visible: !appIcon.visible
                    radius: 13
                    color: Theme.surface

                    Txt {
                        anchors.centerIn: parent
                        text: row.isApp ? "\uf009" : row.modelData.icon
                        font.pixelSize: 13
                        color: row.modelData.kind === "calculation" ? Theme.good : Theme.accentText
                    }
                }
            }

            Column {
                id: texts
                x: 48
                width: parent.width - 48 - sideMarks.width - 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Txt {
                    width: parent.width
                    text: row.modelData.name
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.bold: row.modelData.kind === "calculation"
                }
                Txt {
                    width: parent.width
                    visible: (row.modelData.subtitle ?? "") !== ""
                    text: row.modelData.subtitle ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    color: Theme.textDim
                }
            }

            // Kept star for apps; the sigil as a keycap for mode rows.
            Row {
                id: sideMarks
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Txt {
                    visible: row.isApp && Launcher.isKept(row.modelData.id)
                    text: "\uf005"
                    font.pixelSize: 11
                    color: Theme.warn
                }
                Rectangle {
                    visible: (row.modelData.sigil ?? "") !== ""
                    width: 22
                    height: 20
                    radius: 6
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border

                    Txt {
                        anchors.centerIn: parent
                        text: row.modelData.sigil ?? ""
                        font.pixelSize: 11
                        font.bold: true
                        color: Theme.accentText
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                // On movement, not hover: a row appearing under a resting
                // pointer would otherwise steal the selection on open.
                onPositionChanged: row.ListView.view.currentIndex = row.index
                onClicked: root.run(row.modelData)
            }
        }
    }
}
