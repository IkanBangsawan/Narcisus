import QtQuick
import Quickshell
import qs.config
import qs.components
import qs.services

// The same keys in an ordinary window: one card per group, three columns.
// Escape clears the filter first, then closes.
FloatingWindow {
    id: win

    title: "Narcisus Keys"
    implicitWidth: Theme.px(1100)
    implicitHeight: Theme.px(700)
    color: Theme.bg

    onVisibleChanged: if (!visible) IslandState.keyWindowOpen = false

    BindsData { id: binds }

    readonly property var shownRows: binds.filter(search.text)

    // Put each group in the currently shortest column.
    readonly property var columns: {
        const cols = [[], [], []], size = [0, 0, 0];
        for (const group of binds.order) {
            const items = shownRows.filter(r => r.group === group);
            if (items.length === 0) continue;
            const i = size.indexOf(Math.min(...size));
            cols[i].push({ name: group, items: items });
            size[i] += items.length + 2;
        }
        return cols;
    }

    // Content in logical px, scaled by uiScale like the other windows.
    FocusScope {
        width: parent.width / Theme.uiScale
        height: parent.height / Theme.uiScale
        scale: Theme.uiScale
        transformOrigin: Item.TopLeft
        focus: true

        Keys.onEscapePressed: {
            if (search.text !== "") search.text = "";
            else IslandState.keyWindowOpen = false;
        }

        Item {
        anchors.fill: parent
        anchors.margins: 14

        SearchField {
            id: search
            width: parent.width
            focus: true
            placeholder: "Filter keys"
            note: win.shownRows.length + " keys"
        }

        Flickable {
            anchors.top: search.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            width: parent.width
            contentHeight: grid.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: grid
                width: parent.width
                spacing: 10

                Repeater {
                    model: win.columns

                    delegate: Column {
                        id: column
                        required property var modelData
                        width: (grid.width - 20) / 3
                        spacing: 10

                        Repeater {
                            model: column.modelData

                            delegate: Card {
                                id: card
                                required property var modelData
                                width: column.width
                                height: body.implicitHeight + 20

                                Column {
                                    id: body
                                    x: 12
                                    y: 10
                                    width: parent.width - 24

                                    Txt {
                                        text: card.modelData.name
                                        color: Theme.accentText
                                        font.bold: true
                                        bottomPadding: 4
                                    }

                                    Repeater {
                                        model: card.modelData.items

                                        delegate: KeyRow {
                                            required property var modelData
                                            width: body.width
                                            bind: modelData
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        }
    }
}
