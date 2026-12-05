import QtQuick
import qs.config
import qs.components

// Key sheet inside the island: one searchable list. Read-only.
FocusScope {
    id: root

    width: 520
    height: 440
    focus: true

    BindsData { id: binds }

    readonly property var shownRows: binds.filter(search.text)

    function scroll(d) {
        list.contentY = Math.max(list.originY,
            Math.min(list.originY + Math.max(0, list.contentHeight - list.height), list.contentY + d));
    }

    SearchField {
        id: search
        width: parent.width
        focus: true
        placeholder: "Search keys"
        note: root.shownRows.length + " keys"

        onKeyPressed: e => {
            if (e.key === Qt.Key_Up) root.scroll(-56);
            else if (e.key === Qt.Key_Down) root.scroll(56);
            else if (e.key === Qt.Key_PageUp) root.scroll(-list.height);
            else if (e.key === Qt.Key_PageDown) root.scroll(list.height);
            else return;
            e.accepted = true;
        }
    }

    ListView {
        id: list
        anchors.top: search.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.shownRows

        delegate: Column {
            id: entry
            required property var modelData
            required property int index
            width: ListView.view.width

            Txt {
                visible: entry.index === 0 || root.shownRows[entry.index - 1]?.group !== entry.modelData.group
                height: 28
                verticalAlignment: Text.AlignBottom
                bottomPadding: 4
                text: entry.modelData.group
                color: Theme.accentText
                font.bold: true
            }

            KeyRow {
                width: parent.width
                bind: entry.modelData
            }
        }
    }
}
