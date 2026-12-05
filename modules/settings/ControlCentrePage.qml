import QtQuick
import Quickshell
import qs.config
import qs.components
import qs.services

// Control Centre: the dashboard's grid size, the way into arranging it,
// and the buttons of its top row. (Layout after impasto's ControlsSection.)
// Everything writes through services/DashLayout.qml.
//
// Inline components can't see this file's ids, so whatever they need
// (the page, the drag state) is passed in as a property.
Item {
    id: root

    implicitHeight: body.height
    height: body.height

    // ── building blocks ──

    // "THE PANEL ●" — the dot shows/hides the group's longer note.
    component GroupTitle: Row {
        id: gt
        property string text
        property string note
        property bool open: false
        spacing: 8
        topPadding: 8

        Txt {
            id: gtLabel
            text: gt.text.toUpperCase()
            color: Theme.textDim
            font.bold: true
            font.letterSpacing: 1.2
            font.pixelSize: 11
        }
        Item {
            width: 9
            height: gtLabel.height
            Rectangle {
                anchors.centerIn: parent
                width: 9; height: 9; radius: 5
                color: gt.open ? Theme.accentText : Theme.textMuted
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: gt.open = !gt.open
            }
        }
    }

    component Note: Txt {
        property bool open
        visible: open
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.pixelSize: 11
    }

    // One row of a group card: label on the left, control on the right.
    component SettingRow: Item {
        id: sr
        property string label
        property bool last: false
        default property alias control: holder.data
        width: parent.width
        height: Theme.rowHeight

        Txt {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: sr.label
            font.pixelSize: 13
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

    // 2 3 4 5 [6] — a segmented picker of numbers.
    component Segmented: Rectangle {
        id: seg
        property int from
        property int to
        property int value
        signal picked(int v)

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
                model: seg.to - seg.from + 1

                delegate: Rectangle {
                    required property int index
                    readonly property int n: seg.from + index
                    readonly property bool active: n === seg.value

                    width: 52
                    height: 32
                    radius: 8
                    color: active ? Theme.accent : chipMouse.containsMouse ? Theme.surfaceHi : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Txt {
                        anchors.centerIn: parent
                        text: parent.n
                        font.pixelSize: 13
                        font.bold: parent.active
                        color: parent.active ? "#ffffff" : Theme.textDim
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: seg.picked(parent.n)
                    }
                }
            }
        }
    }

    Column {
    id: body
    width: parent.width
    spacing: Theme.sectionGap

    // ── header ── SettingsWindow draws the page title now (PageHeader). This
    // old one stays hidden; you can delete this whole Row.
    Row {
        visible: false
        spacing: 10
        Txt { text: ""; color: Theme.accent; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
        Txt { text: "Control Centre"; font.pixelSize: 18; font.bold: true }
    }

    // ── THE PANEL ──
    GroupTitle {
        id: panelTitle
        text: "The panel"
    }
    Note {
        open: panelTitle.open
        text: "The dashboard is a grid of this size; each cell fits one quick toggle. "
            + "Edit opens the dashboard with its grid showing: drag a block to move it, pull its corner "
            + "or scroll over it to resize (Shift+scroll = width), × takes it off and the tray under the "
            + "grid puts it back. Columns come and go on both sides alike, so the blocks stay centred; "
            + "a block that no longer fits goes to the tray. Esc or Done leaves."
    }

    Rectangle {
        width: parent.width
        height: panelCol.height
        radius: 16
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        Column {
            id: panelCol
            width: parent.width

            SettingRow {
                label: "Columns"
                Segmented {
                    from: DashLayout.minCols
                    to: DashLayout.maxCols
                    value: DashLayout.cols
                    onPicked: v => DashLayout.setCols(v)
                }
            }
            SettingRow {
                label: "Rows"
                Segmented {
                    from: DashLayout.minRows
                    to: DashLayout.maxRows
                    value: DashLayout.rows
                    onPicked: v => DashLayout.setRows(v)
                }
            }
            SettingRow {
                label: "Arrange the control centre"
                last: true
                Row {
                    spacing: 8
                    Button {
                        text: "Default layout"
                        implicitHeight: 36
                        onClicked: DashLayout.restore()
                    }
                    Button {
                        text: "Edit"
                        implicitHeight: 36
                        onClicked: body.arrange()
                    }
                }
            }
        }
    }

    Txt {
        x: 4
        text: (DashLayout.hidden.length === 0 ? "All blocks on the grid"
                : DashLayout.hidden.length + " off the grid: "
                  + DashLayout.hidden.map(id => DashLayout.blocks[id].name).join(", "))
            + "  ·  " + DashLayout.gridW + " × " + DashLayout.gridH + " px"
        color: Theme.textMuted
        font.pixelSize: 11
    }

    // Edit: close settings, open the dashboard on the focused monitor, arranging.
    function arrange() {
        DashLayout.arranging = true;
        Prefs.windowOpen = false;
        const ws = Niri.workspaces.find(w => w.is_focused);
        IslandState.openRequest(ws?.output ?? Quickshell.screens[0].name, "dashboard");
    }

    // ── THE TOP ROW ──
    GroupTitle {
        id: topTitle
        text: "The top row"
    }
    Note {
        open: topTitle.open
        text: "Small buttons in the dashboard header. The left side follows the clock, the right side "
            + "comes before the battery. Restart, Log out and Power off ask for a second click."
    }

    Rectangle {
        id: topCard
        width: parent.width
        height: topCol.height + 36
        radius: 16
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        Column {
            id: topCol
            x: 18
            y: 18
            width: parent.width - 36
            spacing: 14

            // The header as it will look: [left side] │ [right side]
            Rectangle {
                id: strip
                width: parent.width
                height: 64
                radius: 32
                color: "#000000"
                border.width: 1
                border.color: dnd.over === "left" || dnd.over === "right" ? Theme.accentSoft : Theme.border

                Item {
                    id: leftZone
                    x: 14
                    width: divider.x - 14 - 8
                    height: parent.height

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: 12
                        color: dnd.over === "left" ? Theme.accentBg : "transparent"
                    }
                    Row {
                        id: leftRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Repeater {
                            model: DashLayout.topLeft
                            delegate: DragButton { required property string modelData; bid: modelData; page: root; st: dnd }
                        }
                    }
                }

                Rectangle {
                    id: divider
                    x: parent.width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 38
                    color: Theme.surfaceHi
                }

                Item {
                    id: rightZone
                    x: divider.x + 8
                    width: parent.width - x - 14
                    height: parent.height

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: 12
                        color: dnd.over === "right" ? Theme.accentBg : "transparent"
                    }
                    Row {
                        id: rightRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Repeater {
                            model: DashLayout.topRight
                            delegate: DragButton { required property string modelData; bid: modelData; page: root; st: dnd }
                        }
                    }
                }
            }

            Item {
                width: parent.width
                height: 30
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: dnd.id !== "" ? DashLayout.buttons[dnd.id].name
                        : "Drag a button onto either side; drag it back here to take it off."
                    color: dnd.id !== "" ? Theme.accentText : Theme.textDim
                    font.pixelSize: 12
                }
                Button {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Default buttons"
                    onClicked: DashLayout.restoreTopRow()
                }
            }

            // The pool: buttons not on the row.
            Rectangle {
                id: pool
                width: parent.width
                height: Math.max(80, poolFlow.implicitHeight + 28)
                radius: 14
                color: dnd.over === "pool" ? Theme.accentBg : "transparent"
                border.width: 1
                border.color: dnd.over === "pool" ? Theme.accentSoft : Theme.border

                Flow {
                    id: poolFlow
                    x: 14
                    y: 14
                    width: parent.width - 28
                    spacing: 6
                    Repeater {
                        model: DashLayout.unusedButtons
                        delegate: DragButton { required property string modelData; bid: modelData; page: root; st: dnd }
                    }
                }
                Txt {
                    visible: DashLayout.unusedButtons.length === 0
                    anchors.centerIn: parent
                    text: "Every button is on the row."
                    color: Theme.textMuted
                    font.pixelSize: 11
                }
            }
        }
    }

    }   // body

    // ── drag & drop ──
    // A single ghost at page level follows the pointer; on release the zone
    // under it (left / right / pool) and the index by x decide where it goes.
    QtObject {
        id: dnd
        property string id: ""
        property string over: ""      // "left" | "right" | "pool" | ""
        property point pos            // ghost centre, in root coords
    }

    function zoneAt(p) {
        const zones = [["left", leftZone], ["right", rightZone], ["pool", pool]];
        for (const [name, item] of zones) {
            const q = item.mapFromItem(root, p.x, p.y);
            if (q.x >= 0 && q.y >= 0 && q.x <= item.width && q.y <= item.height) return name;
        }
        return "";
    }

    // Insert position: how many buttons of that row sit left of the pointer.
    function indexIn(row, p) {
        let i = 0;
        for (let k = 0; k < row.children.length; k++) {
            const c = row.children[k];
            if (!c.bid || c.bid === dnd.id) continue;
            const q = c.mapToItem(root, c.width / 2, 0);
            if (q.x < p.x) i++;
        }
        return i;
    }

    function drop() {
        const id = dnd.id, z = dnd.over, p = dnd.pos;
        dnd.id = "";
        dnd.over = "";
        if (z === "left") DashLayout.placeButton(id, "left", indexIn(leftRow, p));
        else if (z === "right") DashLayout.placeButton(id, "right", indexIn(rightRow, p));
        else if (z === "pool") DashLayout.placeButton(id, "", 0);
        // dropped anywhere else: nothing changes
    }

    component DragButton: Rectangle {
        id: db
        property string bid
        property Item page        // the page (root): coordinates + zoneAt/drop
        property QtObject st      // the shared drag state (dnd)
        readonly property bool dragging: st && st.id === bid

        width: 44
        height: 44
        radius: 12
        color: dbMouse.containsMouse ? Theme.surfaceHi : Theme.surface
        border.width: 1
        border.color: Theme.border
        opacity: dragging ? 0.3 : 1

        Txt {
            anchors.centerIn: parent
            text: DashLayout.buttons[db.bid]?.icon ?? ""
            font.pixelSize: 15
            color: DashLayout.buttons[db.bid]?.confirm ? Theme.bad : Theme.text
        }

        MouseArea {
            id: dbMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onPressed: e => {
                db.st.id = db.bid;
                db.st.pos = mapToItem(db.page, e.x, e.y);
                db.st.over = db.page.zoneAt(db.st.pos);
            }
            onPositionChanged: e => {
                if (!pressed) return;
                db.st.pos = mapToItem(db.page, e.x, e.y);
                db.st.over = db.page.zoneAt(db.st.pos);
            }
            onReleased: Qt.callLater(db.page.drop)
        }
    }

    // The ghost (drawn over everything on the page; root is a plain Item,
    // so nothing repositions it).
    Rectangle {
        visible: dnd.id !== ""
        x: dnd.pos.x - width / 2
        y: dnd.pos.y - height / 2
        z: 100
        width: 44
        height: 44
        radius: 12
        color: Theme.accentBg
        border.width: 1
        border.color: Theme.accent

        Txt {
            anchors.centerIn: parent
            text: DashLayout.buttons[dnd.id]?.icon ?? ""
            font.pixelSize: 15
            color: Theme.accentText
        }
    }
}
