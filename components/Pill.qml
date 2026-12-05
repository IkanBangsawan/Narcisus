import QtQuick
import qs.config

// Small rounded container for bar modules.
// Sizes are in logical px (the bar scales the whole strip by Theme.uiScale) and
// are rounded UP to a whole device pixel, so all three bar capsules end on the
// same pixel row at every scale and the content is never clipped.
Rectangle {
    id: root

    default property alias content: row.data
    property alias spacing: row.spacing

    implicitWidth: Theme.snapUp(row.implicitWidth + Theme.pillPadding * 2)
    // Never shorter than its content + padding, so content can't feel cramped.
    implicitHeight: Theme.snapUp(Math.max(Theme.capHeight, row.implicitHeight + Theme.pillPadY * 2))
    radius: Theme.pillRadius
    color: Theme.surface

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.spacing
    }
}
