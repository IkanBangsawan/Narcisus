import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray

// System tray. Icons are decoded at exactly 16px (implicitSize = sourceSize)
// so they don't bloat RAM / iGPU memory.
Row {
    id: root

    required property var window
    spacing: 8
    visible: SystemTray.items.values.length > 0

    Repeater {
        model: SystemTray.items

        delegate: MouseArea {
            id: item
            required property SystemTrayItem modelData

            width: 16
            height: 16
            anchors.verticalCenter: parent.verticalCenter
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor

            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton && !modelData.onlyMenu) {
                    modelData.activate();
                } else if (modelData.hasMenu) {
                    const p = item.mapToItem(null, 0, item.height + 10);
                    modelData.display(root.window, p.x, p.y);
                }
            }

            IconImage {
                anchors.fill: parent
                source: item.modelData.icon
                implicitSize: 16
            }
        }
    }
}
