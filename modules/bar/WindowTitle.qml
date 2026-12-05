import QtQuick
import qs.config
import qs.components
import qs.services

Txt {
    readonly property var win: Niri.focusedWindow

    text: win ? (win.title || win.app_id || "") : "Desktop"
    color: win ? Theme.text : Theme.textDim
    elide: Text.ElideRight
    maximumLineCount: 1
}
