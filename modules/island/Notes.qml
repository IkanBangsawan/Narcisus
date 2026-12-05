import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.components
import qs.services

// Paper-style notes (Impasto "Notes"): a grid of colored cards + "New note".
// Click a card = edit. Esc in the editor = back to the list.
// Saved to ~/.config/narcisus/notes.json (debounced 0.5s, not on every keystroke).
Item {
    id: root

    width: 340
    height: 300
    focus: true

    readonly property var papers: ["#f3eee2", "#f7e1e5", "#dce8f6", "#e2f0e3"]
    readonly property color ink: "#26231f"
    readonly property color inkSoft: "#9926231f"
    property int editing: -1

    FileView {
        id: store
        path: IslandState.dataDir + "/notes.json"
        blockLoading: true
        watchChanges: false

        JsonAdapter {
            id: db
            property var notes: []
        }
    }

    Timer {
        id: saveTimer
        interval: 500
        onTriggered: store.writeAdapter()
    }

    // Island closed while a save is pending: save it right away.
    Component.onDestruction: if (saveTimer.running) store.writeAdapter()

    function update(i, patch) {
        const n = db.notes.slice();
        n[i] = Object.assign({}, n[i], patch, { updated: Date.now() });
        db.notes = n;
        saveTimer.restart();
    }

    function create() {
        const n = db.notes.slice();
        n.unshift({ title: "", body: "", color: n.length % 4, updated: Date.now() });
        db.notes = n;
        open(0);
    }

    function remove(i) {
        const n = db.notes.slice();
        n.splice(i, 1);
        db.notes = n;
        saveTimer.restart();
    }

    function open(i) {
        // Fill the fields BEFORE editing is set, so onTextChanged doesn't
        // count opening a note as an edit (that bumped `updated` every time).
        titleInput.text = db.notes[i].title;
        bodyEdit.text = db.notes[i].body;
        editing = i;
        if (db.notes[i].title === "") titleInput.forceActiveFocus();
        else bodyEdit.forceActiveFocus();
    }

    function back() {
        const i = editing;
        editing = -1;
        // Empty notes are deleted automatically.
        if (i >= 0 && i < db.notes.length && !db.notes[i].title.trim() && !db.notes[i].body.trim())
            remove(i);
        root.forceActiveFocus();
    }

    function deleteCurrent() {
        const i = editing;
        editing = -1;
        remove(i);
        root.forceActiveFocus();
    }

    function ago(t) {
        const m = Math.floor((Date.now() - t) / 60000);
        if (m < 1) return "now";
        if (m < 60) return m + " min";
        const h = Math.floor(m / 60);
        if (h < 24) return h + " h";
        return Math.floor(h / 24) + " d";
    }

    // List of notes
    Flickable {
        anchors.fill: parent
        visible: root.editing < 0
        contentHeight: grid.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Grid {
            id: grid
            columns: 2
            spacing: 10

            Rectangle {
                width: 165
                height: 100
                radius: 14
                color: newMouse.containsMouse ? Theme.surface : "transparent"
                border.width: 1.5
                border.color: Theme.accent

                Column {
                    anchors.centerIn: parent
                    spacing: 2

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "+"
                        font.pixelSize: 22
                        color: Theme.accent
                    }
                    Txt {
                        text: "New note"
                    }
                }

                MouseArea {
                    id: newMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.create()
                }
            }

            Repeater {
                model: db.notes

                delegate: Rectangle {
                    id: noteCard
                    required property var modelData
                    required property int index

                    width: 165
                    height: 100
                    radius: 14
                    color: root.papers[(modelData.color ?? 0) % 4]
                    scale: cardMouse.containsMouse ? 1.02 : 1

                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 4

                        Item {
                            width: parent.width
                            height: 16

                            Txt {
                                width: parent.width - 40
                                text: noteCard.modelData.title || "Untitled"
                                font.bold: true
                                color: root.ink
                                elide: Text.ElideRight
                            }
                            Txt {
                                anchors.right: parent.right
                                text: root.ago(noteCard.modelData.updated)
                                font.pixelSize: 9
                                color: root.inkSoft
                            }
                        }

                        Txt {
                            width: parent.width
                            text: noteCard.modelData.body
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            font.italic: true
                            color: root.inkSoft
                        }
                    }

                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.open(noteCard.index)
                    }
                }
            }
        }
    }

    // Editor
    Rectangle {
        anchors.fill: parent
        visible: root.editing >= 0
        radius: 14
        color: root.editing >= 0 && root.editing < db.notes.length
            ? root.papers[(db.notes[root.editing].color ?? 0) % 4] : Theme.surface

        Keys.onEscapePressed: root.back()

        IconButton {
            id: backBtn
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 8
            icon: "\uf053"
            iconColor: root.ink
            hoverColor: "#1a000000"
            onClicked: root.back()
        }

        IconButton {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            icon: "\uf1f8"
            iconColor: root.inkSoft
            hoverColor: "#1a000000"
            onClicked: root.deleteCurrent()
        }

        TextInput {
            id: titleInput
            anchors.top: backBtn.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            anchors.topMargin: 6
            font.family: Theme.font
            font.pixelSize: 16
            font.bold: true
            color: root.ink
            selectByMouse: true
            selectionColor: "#552f6bf0"
            clip: true
            onTextChanged: if (root.editing >= 0) root.update(root.editing, { title: text })
            Keys.onReturnPressed: bodyEdit.forceActiveFocus()
            Keys.onEnterPressed: bodyEdit.forceActiveFocus()

            Txt {
                visible: titleInput.text === ""
                text: "Title"
                font.pixelSize: 16
                font.bold: true
                color: root.inkSoft
            }
        }

        Flickable {
            id: bodyFlick
            anchors.top: titleInput.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            anchors.topMargin: 8
            contentHeight: bodyEdit.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: bodyEdit
                width: bodyFlick.width
                height: Math.max(bodyFlick.height, contentHeight)
                font.family: Theme.font
                font.pixelSize: 13
                font.italic: true
                color: root.ink
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                selectionColor: "#552f6bf0"
                onTextChanged: if (root.editing >= 0) root.update(root.editing, { body: text })
                onCursorRectangleChanged: {
                    // Scroll along with the cursor while typing.
                    if (cursorRectangle.y + cursorRectangle.height > bodyFlick.contentY + bodyFlick.height)
                        bodyFlick.contentY = cursorRectangle.y + cursorRectangle.height - bodyFlick.height;
                    else if (cursorRectangle.y < bodyFlick.contentY)
                        bodyFlick.contentY = cursorRectangle.y;
                }

                Txt {
                    visible: bodyEdit.text === ""
                    text: "Write something…"
                    font.pixelSize: 13
                    font.italic: true
                    color: root.inkSoft
                }
            }
        }
    }
}
