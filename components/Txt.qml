import QtQuick
import qs.config

Text {
    color: Theme.text
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    verticalAlignment: Text.AlignVCenter
    // Native text is rasterised at 1x and then stretched by a parent's scale
    // (blurry at uiScale != 1). Qt's own renderer draws glyphs as distance fields,
    // which stay sharp under any scale. At exactly 1x native hinting looks best.
    renderType: Theme.uiScale === 1 ? Text.NativeRendering : Text.QtRendering
}
