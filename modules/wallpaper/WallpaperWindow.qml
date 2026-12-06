import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services

// The wallpaper of one monitor, drawn by Quickshell on the background layer.
// Two Images: the new picture loads hidden, fades in over the old one, then the
// old texture is released (one decoded picture per screen at rest).
// niri/narcisus.kdl puts this namespace into the overview backdrop.
PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1   // cover the whole output, under bars and their zones
    color: Theme.bg

    WlrLayershell.namespace: "narcisus-wallpaper"
    WlrLayershell.layer: WlrLayer.Background

    property Image front: first       // picture on screen
    property Image incoming: null     // picture loading / fading in

    readonly property string target: WallpaperState.path
    onTargetChanged: show(target)
    Component.onCompleted: show(target)

    function url(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function show(path) {
        if (path === "") return;
        // A change during a change: drop the half-done one.
        fade.stop();
        if (incoming) {
            incoming.opacity = 0;
            incoming.source = "";
            incoming = null;
        }
        const next = url(path);
        if (front.source.toString() === next) return;

        const back = front === first ? second : first;
        back.opacity = 0;
        back.z = 1;
        front.z = 0;
        incoming = back;
        back.source = next;
    }

    function commit() {
        const old = front;
        front = incoming;
        incoming = null;
        old.source = "";
        old.opacity = 0;
    }

    function statusChanged(img) {
        if (img !== incoming) return;
        if (img.status === Image.Ready) {
            fade.target = img;
            fade.restart();
        } else if (img.status === Image.Error) {
            incoming = null;
            img.source = "";
            // Broken or deleted file: show the bundled picture instead.
            if (target !== WallpaperState.bundled) show(WallpaperState.bundled);
        }
    }

    // Decode at the monitor's size, not the file's.
    readonly property int decodeW: Math.round(modelData.width * modelData.devicePixelRatio)
    readonly property int decodeH: Math.round(modelData.height * modelData.devicePixelRatio)

    // Inline components can't see ids from outside, so sizes are passed in.
    component Layer: Image {
        anchors.fill: parent
        opacity: 0
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
    }

    Layer {
        id: first
        sourceSize.width: win.decodeW
        sourceSize.height: win.decodeH
        onStatusChanged: win.statusChanged(first)
    }
    Layer {
        id: second
        sourceSize.width: win.decodeW
        sourceSize.height: win.decodeH
        onStatusChanged: win.statusChanged(second)
    }

    NumberAnimation {
        id: fade
        property: "opacity"
        to: 1
        duration: Theme.lowPower ? 0 : 450
        easing.type: Easing.InOutQuad
        // finished() is not emitted by stop(), only by a completed fade.
        onFinished: win.commit()
    }
}
