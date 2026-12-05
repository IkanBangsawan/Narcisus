import QtQuick
import qs.config
import qs.components
import qs.services

// App mode: tabs (Calendar, Notes, Calculator, Games, Pet) + back to the dashboard.
// Only ONE page is loaded at a time.
Item {
    id: root

    readonly property Item pageItem: pageLoader.item
    width: Math.max(pageItem ? pageItem.width : 268, topRow.implicitWidth)
    height: topRow.height + 14 + (pageItem ? pageItem.height : 200)
    focus: true

    // The page that is painted. It trails IslandState.page by one fade-out, so two
    // pages are never on screen together and the old one is destroyed (its timers,
    // its camera) BEFORE the new one loads. -1 = nothing loaded yet: the first page
    // loads straight away, without building page 0 first.
    property int painted: -1
    Component.onCompleted: painted = IslandState.page

    Connections {
        target: IslandState
        function onPageChanged() {
            if (Theme.animFast > 0 && root.painted >= 0) swap.restart();
            else root.painted = IslandState.page;
        }
    }

    // Runs for one fade only; nothing ticks while a page just sits there.
    Timer {
        id: swap
        interval: Theme.animFast
        onTriggered: root.painted = IslandState.page
    }

    function switchPage(delta) {
        const n = IslandState.pages.length;
        IslandState.page = (IslandState.page + delta + n) % n;
    }

    Keys.onTabPressed: switchPage(1)
    Keys.onBacktabPressed: switchPage(-1)

    Row {
        id: topRow
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "\uf053"
            onClicked: IslandState.mode = "dashboard"
        }

        Row {
            spacing: 4

            Repeater {
                model: IslandState.pages

                delegate: Rectangle {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool active: IslandState.page === index

                    width: tabRow.implicitWidth + 20
                    height: 28
                    radius: 14
                    color: active ? Theme.accent
                        : tabMouse.containsMouse ? Theme.surfaceHi : "transparent"

                    Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 6

                        Txt {
                            text: tab.modelData.icon
                            font.pixelSize: 13
                            color: tab.active ? "#ffffff" : Theme.textDim
                        }
                        Txt {
                            visible: tab.active
                            text: tab.modelData.name
                            font.bold: true
                            color: "#ffffff"
                        }
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: IslandState.page = tab.index
                    }
                }
            }
        }
    }

    Loader {
        id: pageLoader
        anchors.top: topRow.bottom
        anchors.topMargin: 14
        anchors.horizontalCenter: parent.horizontalCenter
        focus: true

        // Same cross-fade as the island's own face swap (Island.qml).
        opacity: root.painted === IslandState.page ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
        }

        source: root.painted < 0 ? "" : IslandState.pages[root.painted].file
    }
}
