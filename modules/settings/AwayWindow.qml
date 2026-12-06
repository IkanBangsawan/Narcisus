import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Click-away window for the monitors Settings is NOT on.
// SettingsWindow covers only the monitor it opened on. Niri has no focus grab, so
// on every other monitor this transparent full-screen window (WlrLayer.Overlay,
// no keyboard focus) is the "outside": any click, any button, closes Settings.
// Loaded by shell.qml through a LazyLoader + Variants, only while Settings is open.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    // Hidden on the Settings monitor (its own backdrop is there) and until that
    // monitor is known, so it never sits on top of the Settings card.
    visible: IslandState.settingsOutput !== "" && modelData.name !== IslandState.settingsOutput

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.namespace: "narcisus-settings-away"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: Prefs.windowOpen = false
    }
}
