import QtQuick
import QtQuick.Effects
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services

// Camera: an island app page (IslandState.pages, file "Camera.qml").
// Idea from Impasto's CameraPanel, without its virtual-camera server: the
// webcam is opened HERE and only while this page is on screen.
//
//   · Nothing holds the device while the page is closed: AppView destroys this
//     file when you leave the tab or the island folds.
//   · Inside the page, Camera / CaptureSession / VideoOutput live in a Loader
//     that is active only while `qtRun` is true. `run` goes false the moment the
//     island starts to close (IslandState.closing), the power button is off, or a
//     device switch is under way. Then camera.active is set to false explicitly
//     and the Loader destroys the whole tree: LED off, RAM back to 0 MB.
//   · A plain QtQuick Loader, not Quickshell's LazyLoader: LazyLoader builds
//     non-Item objects and windows, and this content is an Item inside the card.
//
// EFFECTS (Prefs.cameraEffect), two layers:
//
//   Layer 1, GPU, inside QML: natural, palette, mono, warm, pixel, glow, crt.
//     Built from QtQuick.Effects.MultiEffect and ShaderEffectSource (no .qsb to
//     compile, no process, no CPU work). The look sits in a Loader that exists
//     only for the chosen effect, so "natural" costs nothing at all. palette and
//     warm follow Theme.accent / Theme.warn, so a wallpaper change retints them.
//
//   Layer 2, AR, on demand: blur, stage, shades, crown, sparkle, ears, halo.
//     scripts/cam_fx.py (OpenCV + MediaPipe) opens the webcam ITSELF, draws on
//     the frames and writes them to $XDG_RUNTIME_DIR/narcisus-camfx/frame.jpg;
//     this page shows that file. Only one of the two owns the device at a time:
//     picking an AR effect releases Qt's camera first, then starts the helper;
//     picking a layer-1 effect (or leaving the tab, or the island folding) kills
//     the helper first, then gives the camera back to Qt. The helper also exits
//     alone if the shell dies. Libraries are checked (cheaply) when an AR effect
//     is first picked; if they are missing the preview says so and the layer-1
//     effects keep working.
//
// PHOTOS: ~/Pictures/Camera/Camera_yyyyMMdd_HHmmss.jpg, with the active effect.
//   natural : the sensor's picture at full resolution (ImageCapture)
//   layer 1 : the effect as drawn, grabbed from the scene (about 1280 px wide)
//   AR      : the helper's own frame (960 x 540)
// Mirror/flip only change the preview; the saved file is never mirrored.
//
// Keys: Space / Enter = photo, Left / Right = previous / next effect. Esc goes
// back (handled by Island.qml).
// Everything is in logical pixels: the island scales the whole card (Theme.uiScale).
Item {
    id: root

    width: 420
    height: frame.height + 8 + 34 + 8 + 32
    focus: true

    readonly property string dir: Quickshell.env("HOME") + "/Pictures/Camera"
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/narcisus-camfx"
    readonly property string frameFile: runDir + "/frame.jpg"

    property bool wanted: true       // power button
    property bool paused: false      // short gap while switching device
    readonly property bool run: wanted && !paused && !IslandState.closing

    property string notice: ""
    property bool noticeBad: false
    property string stamp: ""
    property bool shooting: false

    // ── effects ──
    // ar: made by scripts/cam_fx.py. face: needs a face in view to show anything.
    readonly property var effects: [
        { id: "natural", label: "Natural",      ar: false, face: false, mark: "" },
        { id: "palette", label: "Palette",      ar: false, face: false, mark: "" },
        { id: "mono",    label: "Mono",         ar: false, face: false, mark: "" },
        { id: "warm",    label: "Warm",         ar: false, face: false, mark: "" },
        { id: "pixel",   label: "Retro Pixel",  ar: false, face: false, mark: "" },
        { id: "glow",    label: "Soft Glow",    ar: false, face: false, mark: "" },
        { id: "crt",     label: "CRT",          ar: false, face: false, mark: "" },
        { id: "blur",    label: "Blur back",    ar: true,  face: false, mark: "🫧" },
        { id: "stage",   label: "Centre Stage", ar: true,  face: true,  mark: "🎯" },
        { id: "shades",  label: "Shades",       ar: true,  face: true,  mark: "🕶️" },
        { id: "crown",   label: "Crown",        ar: true,  face: true,  mark: "👑" },
        { id: "sparkle", label: "Sparkle",      ar: true,  face: true,  mark: "✨" },
        { id: "ears",    label: "Cat Ears",     ar: true,  face: true,  mark: "🐱" },
        { id: "halo",    label: "Angel Halo",   ar: true,  face: true,  mark: "😇" }
    ]

    readonly property var fxInfo: {
        for (let i = 0; i < effects.length; i++)
            if (effects[i].id === Prefs.cameraEffect) return effects[i];
        return effects[0];
    }
    readonly property string fxId: fxInfo.id
    readonly property bool ar: fxInfo.ar
    readonly property int fxIndex: effects.indexOf(fxInfo)

    // The grade of each GPU look (MultiEffect). The bindings follow the theme.
    readonly property var looks: ({
        palette: { sat: -1.0, con: 0.14,  bri: 0.0,   col: 0.80, tint: Theme.accent },
        mono:    { sat: -1.0, con: 0.40,  bri: 0.02,  col: 0.0 },
        warm:    { sat: 0.15, con: 0.06,  bri: 0.04,  col: 0.32, tint: Theme.warn },
        glow:    { sat: 0.20, con: -0.06, bri: 0.06,  col: 0.10, tint: Theme.warn },
        crt:     { sat: 0.30, con: 0.22,  bri: -0.02, col: 0.12, tint: Theme.good }
    })

    function swatch(id) {
        switch (id) {
        case "palette": return Theme.accent;
        case "mono":    return "#9a9a9a";
        case "warm":    return Theme.warn;
        case "pixel":   return "#7aa2ff";
        case "glow":    return "#f5d0ff";
        case "crt":     return Theme.good;
        default:        return Theme.textDim;
        }
    }

    function chooseEffect(id) {
        let info = null;
        for (let i = 0; i < effects.length; i++)
            if (effects[i].id === id) info = effects[i];
        if (!info) return;
        // Picking an AR effect again is also the "try again" after an error or
        // after installing the libraries.
        arFailed = false;
        arText = "";
        if (info.ar && depsState === "missing") depsState = "unknown";
        Prefs.cameraEffect = id;
        if (info.ar) ensureDeps();
    }

    function stepEffect(d) {
        const n = effects.length;
        chooseEffect(effects[((fxIndex + d) % n + n) % n].id);
    }

    // ── AR helper (scripts/cam_fx.py) ──
    property string depsState: "unknown"   // unknown | checking | ok | missing
    property string depsMissing: ""
    property bool arFailed: false
    property string arText: ""
    property bool arLive: false            // the first frame has arrived
    property int frameNo: 0
    property int faces: -1
    property bool settling: false          // the helper just let the camera go

    // The helper runs only while an AR effect is shown and the libraries are there.
    readonly property bool wantPy: run && ar && depsState === "ok" && devIndex >= 0 && !arFailed
    // Qt's camera runs only for layer-1 effects and never while the helper holds the device.
    readonly property bool qtRun: run && !ar && !py.running && !settling

    // venv first (~/.local/share/narcisus/camfx), else the system python.
    function pyCmd(args) {
        return ["sh", "-c",
                "P=\"$HOME/.local/share/narcisus/camfx/bin/python\"; [ -x \"$P\" ] || P=python3; exec \"$P\" \"$@\"",
                "sh", Quickshell.shellPath("scripts/cam_fx.py")].concat(args);
    }

    // "#rrggbb" of a theme colour, for the helper.
    function hex(c) {
        return "#" + String(c).slice(-6);
    }

    function ensureDeps() {
        if (depsState === "ok" || depsState === "checking") return;
        depsState = "checking";
        depsMissing = "";
        chk.command = pyCmd(["check"]);
        chk.running = true;
        chkGuard.restart();
    }

    Process {
        id: chk
        stdout: StdioCollector {
            onStreamFinished: {
                chkGuard.stop();
                if (root.depsState !== "checking") return;
                try {
                    const r = JSON.parse(text.trim().split("\n").pop());
                    root.depsMissing = (r.missing || []).join(", ");
                    root.depsState = r.ok ? "ok" : "missing";
                } catch (e) {
                    root.depsMissing = "python3";
                    root.depsState = "missing";
                }
            }
        }
    }

    Timer {
        id: chkGuard
        interval: 8000
        onTriggered: if (root.depsState === "checking") {
            root.depsMissing = "python3";
            root.depsState = "missing";
        }
    }

    onWantPyChanged: {
        if (wantPy) startWait.restart();
        else {
            startWait.stop();
            stopPy();
        }
    }

    // Qt's camera has to be gone before the helper opens the same device.
    Timer {
        id: startWait
        interval: 300
        onTriggered: root.startPy()
    }

    function startPy() {
        if (!wantPy || py.running) return;
        if (cam.item) {
            startWait.restart();
            return;
        }
        arLive = false;
        faces = -1;
        py.command = pyCmd(["run",
            "--effect", fxId,
            "--out", runDir,
            "--path", pathOf(device),
            "--name", devIndex >= 0 ? device.description : "",
            "--nth", String(nthOf(devIndex)),
            "--accent", hex(Theme.accent),
            "--gold", hex(Theme.warn)]);
        py.running = true;
    }

    // SIGTERM first (the helper releases the camera and deletes its frame),
    // SIGKILL if it does not answer.
    function stopPy() {
        if (!py.running) return;
        py.signal(15);
        killGuard.restart();
    }

    Timer {
        id: killGuard
        interval: 1500
        onTriggered: if (py.running) py.signal(9)
    }

    function sendPy(obj) {
        if (py.running) py.write(JSON.stringify(obj) + "\n");
    }

    Process {
        id: py
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.arLine(line) }
        stderr: SplitParser { onRead: line => root.arErr = line }
        onExited: code => {
            killGuard.stop();
            root.arLive = false;
            root.faces = -1;
            if (root.shooting && root.ar) root.photoFailed("The camera stopped");
            if (root.wantPy) {
                root.arFailed = true;
                if (root.arText === "")
                    root.arText = "The AR helper stopped (code " + code + ")" + (root.arErr !== "" ? ": " + root.arErr : "");
            }
            root.settling = true;
            settleTimer.restart();
        }
    }

    property string arErr: ""

    // A moment between the helper letting go of the device and Qt taking it.
    Timer {
        id: settleTimer
        interval: 200
        onTriggered: root.settling = false
    }

    function arLine(line) {
        if (line.startsWith("F ")) {
            const p = line.split(" ");
            frameNo = parseInt(p[1]);
            faces = parseInt(p[2]);
            if (!arLive) arLive = true;
            return;
        }
        if (line.charAt(0) !== "{") return;
        let m;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.saved) photoSaved(m.saved);
        else if (m.snap_error) photoFailed(m.snap_error);
        else if (m.error) {
            arFailed = true;
            arText = m.msg || m.error;
        }
    }

    onFxIdChanged: if (ar) sendPy({ cmd: "effect", id: fxId })

    // Wallpaper change: the helper's colours follow, once the theme fade settles.
    Timer {
        id: palTimer
        interval: 500
        onTriggered: root.sendPy({ cmd: "palette", accent: root.hex(Theme.accent), gold: root.hex(Theme.warn) })
    }
    Connections {
        target: Theme
        function onAccentChanged() { if (py.running) palTimer.restart(); }
    }

    // ── devices ──
    // MediaDevices only lists; it does not open anything.
    MediaDevices { id: media }

    readonly property var inputs: media.videoInputs

    // Two entries can share a name (an RGB and an IR sensor often do), so the
    // saved key is "<name>#<n>".
    function keyOf(i) {
        const d = inputs[i].description;
        let n = 0;
        for (let k = 0; k < i; k++)
            if (inputs[k].description === d) n++;
        return d + "#" + n;
    }

    // Which of the same-named devices index i is (0 = first).
    function nthOf(i) {
        if (i < 0) return 0;
        const d = inputs[i].description;
        let n = 0;
        for (let k = 0; k < i; k++)
            if (inputs[k].description === d) n++;
        return n;
    }

    // The /dev/videoN node, when the backend reports it as the device id.
    function pathOf(dev) {
        try {
            const v = dev.id;
            const s = typeof v === "string" ? v : String.fromCharCode.apply(null, new Uint8Array(v));
            return s.indexOf("/dev/") === 0 ? s : "";
        } catch (e) {
            return "";
        }
    }

    readonly property int devIndex: {
        const n = inputs.length;
        for (let i = 0; i < n; i++)
            if (keyOf(i) === Prefs.cameraDevice) return i;
        const def = media.defaultVideoInput.description;
        for (let i = 0; i < n; i++)
            if (inputs[i].description === def) return i;
        return n > 0 ? 0 : -1;
    }
    readonly property var device: devIndex >= 0 ? inputs[devIndex] : media.defaultVideoInput
    readonly property string deviceName: devIndex < 0 ? "No camera found"
        : device.description + (pathOf(device) !== "" ? "  ·  " + pathOf(device) : "")

    function cycle(d) {
        const n = inputs.length;
        if (n < 2) return;
        // Let the old device go before the new one opens.
        paused = true;
        Prefs.cameraDevice = keyOf((devIndex + d + n) % n);
        resume.restart();
    }

    Timer {
        id: resume
        interval: 250
        onTriggered: root.paused = false
    }

    // ── photo ──
    function shoot() {
        if (shooting) return;
        if (ar ? !(py.running && arLive) : !cam.item) return;
        shooting = true;
        stamp = Qt.formatDateTime(new Date(), "yyyyMMdd_HHmmss");
        guard.restart();
        mk.running = true;
    }

    function say(text, bad) {
        notice = text;
        noticeBad = bad;
        noticeTimer.restart();
    }

    function photoSaved(path) {
        shooting = false;
        guard.stop();
        flash.restart();
        say("Saved " + path.split("/").pop(), false);
    }

    function photoFailed(msg) {
        shooting = false;
        guard.stop();
        say(msg || "Could not save the photo", true);
    }

    Process {
        id: mk
        command: ["mkdir", "-p", root.dir]
        onExited: {
            const path = root.dir + "/Camera_" + root.stamp + ".jpg";
            if (root.ar) {
                if (py.running) root.sendPy({ cmd: "snap", path: path });
                else root.shooting = false;
            } else if (cam.item) {
                cam.item.snap(path);
            } else {
                root.shooting = false;
            }
        }
    }

    // A capture that never answers must not leave the shutter dead.
    Timer {
        id: guard
        interval: 5000
        onTriggered: root.photoFailed("The camera did not answer")
    }

    Timer {
        id: noticeTimer
        interval: 2800
        onTriggered: root.notice = ""
    }

    // Turn the camera off BEFORE the tree is destroyed (see header comment).
    onQtRunChanged: if (!qtRun && cam.item) cam.item.stop()

    // Leaving the tab with the helper running: it gets SIGTERM here, and would
    // quit on its own anyway (stdin closes, parent pid changes).
    Component.onDestruction: {
        if (cam.item) cam.item.stop();
        if (py.running) py.signal(15);
    }

    Component.onCompleted: if (ar) ensureDeps()

    Keys.onSpacePressed: shoot()
    Keys.onReturnPressed: shoot()
    Keys.onEnterPressed: shoot()
    Keys.onLeftPressed: stepEffect(-1)
    Keys.onRightPressed: stepEffect(1)

    component ToolButton: IconButton {
        id: tb
        property bool on: false

        implicitWidth: 32
        implicitHeight: 32
        color: on ? Theme.accentBg : th.hovered ? Theme.surfaceHi : Theme.surface
        iconColor: on ? Theme.accentText : Theme.textDim

        HoverHandler { id: th }
    }

    // What the preview says while there is no picture.
    readonly property string status: {
        if (devIndex < 0) return "No camera found.";
        if (!wanted) return "Camera off";
        if (paused) return "Switching…";
        if (ar) {
            if (depsState === "missing")
                return "AR effects need " + (depsMissing !== "" ? depsMissing : "OpenCV and MediaPipe")
                    + ". Install them (see the Camera notes), then tap the effect again. The colour effects work without them.";
            if (arFailed) return arText !== "" ? arText : "The AR helper could not start. Tap the effect to retry.";
            if (depsState !== "ok") return "Checking the AR libraries…";
            return "Starting " + fxInfo.label + "…";
        }
        return "Waking the camera…";
    }

    // ── preview ──
    ClippingRectangle {
        id: frame
        width: parent.width
        height: 236
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: Theme.border

        Txt {
            anchors.centerIn: parent
            width: parent.width * 0.86
            visible: cam.item === null && !root.arLive
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: root.ar && (root.depsState === "missing" || root.arFailed) ? Theme.warn : Theme.textDim
            text: root.status
        }

        // Layer 1: Qt's camera, with the GPU look of the effect.
        Loader {
            id: cam
            anchors.fill: parent
            active: root.qtRun && root.devIndex >= 0
            sourceComponent: liveComponent
        }

        // Layer 2: the frames cam_fx.py writes. Exists only for an AR effect.
        Loader {
            id: arView
            anchors.fill: parent
            active: root.ar && root.depsState === "ok" && root.wanted
            sourceComponent: Item {
                id: arBox

                Item {
                    anchors.fill: parent
                    visible: root.arLive
                    transform: Scale {
                        origin.x: arBox.width / 2
                        origin.y: arBox.height / 2
                        xScale: Prefs.cameraMirror ? -1 : 1
                        yScale: Prefs.cameraFlip ? -1 : 1
                    }

                    Image {
                        anchors.fill: parent
                        cache: false
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        source: root.arLive ? "file://" + root.frameFile + "?" + root.frameNo : ""
                    }
                }
            }
        }

        // Device name, top-left
        Rectangle {
            visible: cam.item !== null || root.arLive
            x: 10
            y: 10
            width: Math.min(frame.width - 20, label.implicitWidth + 20)
            height: 22
            radius: 11
            color: "#99000000"

            Txt {
                id: label
                anchors.centerIn: parent
                width: parent.width - 20
                elide: Text.ElideRight
                text: root.device.description + (root.ar ? "  ·  AR" : "")
                font.pixelSize: 10
                color: "#ffffff"
            }
        }

        // An AR mark needs a face
        Rectangle {
            visible: root.ar && root.arLive && root.fxInfo.face && root.faces === 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            width: noFace.implicitWidth + 20
            height: 22
            radius: 11
            color: "#99000000"

            Txt {
                id: noFace
                anchors.centerIn: parent
                text: "No face in view"
                font.pixelSize: 10
                color: "#ffffff"
            }
        }

        // Flash of a photo being taken
        Rectangle {
            anchors.fill: parent
            color: "#ffffff"
            opacity: 0

            NumberAnimation on opacity {
                id: flash
                running: false
                from: 0.8
                to: 0
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }

        // Shutter
        Rectangle {
            visible: cam.item !== null || root.arLive
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            width: 44
            height: 44
            radius: 22
            color: "transparent"
            border.width: 3
            border.color: "#ffffff"
            opacity: root.shooting ? 0.5 : 1

            Rectangle {
                anchors.centerIn: parent
                width: press.pressed ? 28 : 34
                height: width
                radius: width / 2
                color: "#ffffff"

                Behavior on width { NumberAnimation { duration: 90 } }
            }

            MouseArea {
                id: press
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shoot()
            }
        }

        // Result of the last photo / camera error
        Rectangle {
            visible: root.notice !== ""
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 10
            width: Math.min(parent.width - 100, noteText.implicitWidth + 20)
            height: 24
            radius: 12
            color: root.noticeBad ? Theme.bad : "#cc000000"

            Txt {
                id: noteText
                anchors.centerIn: parent
                width: parent.width - 20
                elide: Text.ElideRight
                text: root.notice
                font.pixelSize: 10
                color: "#ffffff"
            }
        }
    }

    // ── effect strip ──
    // One chip per effect: a colour dot for the GPU looks, the emoji of the
    // mark for the AR ones. The wheel scrolls it sideways; Left / Right step it.
    ListView {
        id: fxBar
        y: frame.height + 8
        width: parent.width
        height: 34
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.effects
        currentIndex: root.fxIndex
        highlightFollowsCurrentItem: false

        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        Component.onCompleted: positionViewAtIndex(root.fxIndex, ListView.Center)

        WheelHandler {
            onWheel: ev => {
                const d = ev.angleDelta.y !== 0 ? ev.angleDelta.y : ev.angleDelta.x;
                fxBar.contentX = Math.max(0, Math.min(Math.max(0, fxBar.contentWidth - fxBar.width), fxBar.contentX - d));
            }
        }

        delegate: Rectangle {
            id: chip
            required property var modelData
            readonly property bool active: root.fxId === modelData.id

            height: 34
            width: chipRow.implicitWidth + 26
            radius: 17
            color: active ? Theme.accent : cm.containsMouse ? Theme.surfaceHi : Theme.surface
            border.width: 1
            border.color: active ? Theme.accent : Theme.border

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    visible: !chip.modelData.ar
                    anchors.verticalCenter: parent.verticalCenter
                    width: 9
                    height: 9
                    radius: 5
                    color: root.swatch(chip.modelData.id)
                    border.width: 1
                    border.color: chip.active ? Theme.inkOnAccent : Theme.border
                }
                Txt {
                    visible: chip.modelData.ar
                    text: chip.modelData.mark
                    font.pixelSize: 13
                }
                Txt {
                    text: chip.modelData.label
                    font.pixelSize: 11
                    font.bold: chip.active
                    color: chip.active ? Theme.inkOnAccent : Theme.textDim
                }
            }

            MouseArea {
                id: cm
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.chooseEffect(chip.modelData.id)
            }
        }
    }

    // ── controls ──
    Item {
        y: frame.height + 8 + fxBar.height + 8
        width: parent.width
        height: 32

        // Device picker: ‹ name ›
        Rectangle {
            anchors.left: parent.left
            anchors.right: tools.left
            anchors.rightMargin: 10
            height: 32
            radius: 16
            color: Theme.surface
            border.width: 1
            border.color: Theme.border

            IconButton {
                id: prev
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 24
                implicitHeight: 24
                icon: "\uf053"
                enabled: root.inputs.length > 1
                opacity: enabled ? 1 : 0.35
                onClicked: root.cycle(-1)
            }

            IconButton {
                id: next
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 24
                implicitHeight: 24
                icon: "\uf054"
                enabled: root.inputs.length > 1
                opacity: enabled ? 1 : 0.35
                onClicked: root.cycle(1)
            }

            Txt {
                anchors.left: prev.right
                anchors.right: next.left
                anchors.margins: 6
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.deviceName
                font.pixelSize: 11
            }
        }

        Row {
            id: tools
            anchors.right: parent.right
            spacing: 4

            ToolButton {
                icon: "\uf07e"   // arrows-h: mirror
                on: Prefs.cameraMirror
                onClicked: Prefs.cameraMirror = !Prefs.cameraMirror
            }
            ToolButton {
                icon: "\uf07d"   // arrows-v: flip
                on: Prefs.cameraFlip
                onClicked: Prefs.cameraFlip = !Prefs.cameraFlip
            }
            ToolButton {
                icon: "\uf07c"   // folder
                onClicked: {
                    IslandState.closeRequested();
                    Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", root.dir]);
                }
            }
            ToolButton {
                icon: "\uf011"   // power
                on: root.wanted
                onClicked: root.wanted = !root.wanted
            }
        }
    }

    // ── layer 1: the part that holds the webcam through Qt ──
    Component {
        id: liveComponent

        Item {
            id: live

            function snap(path) {
                if (root.fxId === "natural") {
                    // Full-resolution picture straight from the sensor.
                    if (imgCap.readyForCapture) imgCap.captureToFile(path);
                    else root.photoFailed("The camera is not ready yet");
                    return;
                }
                // An effect: save what the stage draws (not mirrored, see `view`).
                const ok = stage.grabToImage(result => {
                    if (result.saveToFile(path)) root.photoSaved(path);
                    else root.photoFailed("Could not save the photo");
                }, Qt.size(1280, Math.round(1280 * stage.height / Math.max(1, stage.width))));
                if (!ok) root.photoFailed("Could not grab the picture");
            }

            // Breaks the binding on purpose: after this the camera stays off.
            function stop() {
                camera.active = false;
            }

            CaptureSession {
                camera: Camera {
                    id: camera
                    cameraDevice: root.device
                    active: root.qtRun
                    onErrorOccurred: (error, msg) => root.say(msg || "The camera could not be opened", true)
                }
                imageCapture: ImageCapture {
                    id: imgCap
                    onImageSaved: (id, path) => root.photoSaved(path)
                    onErrorOccurred: (id, error, msg) => root.photoFailed(msg)
                }
                videoOutput: output
            }

            // Mirror / flip live on this wrapper, so grabbing `stage` gives the
            // unmirrored picture.
            Item {
                id: view
                anchors.fill: parent
                transform: Scale {
                    origin.x: view.width / 2
                    origin.y: view.height / 2
                    xScale: Prefs.cameraMirror ? -1 : 1
                    yScale: Prefs.cameraFlip ? -1 : 1
                }

                Item {
                    id: stage
                    anchors.fill: parent

                    VideoOutput {
                        id: output
                        anchors.fill: parent
                        fillMode: VideoOutput.PreserveAspectCrop
                    }

                    // The look of the chosen effect. Empty for "natural": the
                    // picture is drawn as it comes, with no extra texture.
                    Loader {
                        anchors.fill: parent
                        sourceComponent: root.fxId === "natural" ? null
                            : root.fxId === "pixel" ? pixelLook : gradeLook
                    }
                }
            }

            // palette / mono / warm / glow / crt: one grade of the picture, plus
            // a blurred copy for the glow and scanlines for the CRT.
            Component {
                id: gradeLook

                Item {
                    readonly property var look: root.looks[root.fxId] ?? root.looks.mono

                    ShaderEffectSource {
                        id: src
                        anchors.fill: parent
                        sourceItem: output
                        hideSource: true
                        live: true
                        visible: false
                        textureSize: Qt.size(960, 540)
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: src
                        saturation: look.sat
                        contrast: look.con
                        brightness: look.bri
                        colorization: look.col
                        colorizationColor: look.tint !== undefined ? look.tint : "#ffffff"
                    }

                    // Soft glow: the same picture, blurred and brightened, laid over the sharp one.
                    MultiEffect {
                        visible: root.fxId === "glow"
                        anchors.fill: parent
                        source: src
                        opacity: 0.55
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 48
                        brightness: 0.22
                        saturation: 0.25
                    }

                    Loader {
                        anchors.fill: parent
                        active: root.fxId === "crt"
                        sourceComponent: scanlines
                    }
                }
            }

            // Retro pixel: averaged down (mipmaps), then drawn at 112 x 63 with
            // nearest-neighbour filtering, so every texel is a sharp block.
            Component {
                id: pixelLook

                Item {
                    ShaderEffectSource {
                        id: wide
                        anchors.fill: parent
                        sourceItem: output
                        hideSource: true
                        live: true
                        visible: false
                        mipmap: true
                        textureSize: Qt.size(960, 540)
                    }

                    ShaderEffectSource {
                        anchors.fill: parent
                        sourceItem: wide
                        live: true
                        smooth: false
                        textureSize: Qt.size(112, 63)
                    }
                }
            }

            // CRT: scanlines every third pixel and darker edges.
            Component {
                id: scanlines

                Item {
                    Column {
                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: Math.ceil(frame.height / 3)

                            Rectangle {
                                width: frame.width
                                height: 1
                                color: "#3a000000"
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#55000000" }
                            GradientStop { position: 0.2; color: "#00000000" }
                            GradientStop { position: 0.8; color: "#00000000" }
                            GradientStop { position: 1.0; color: "#55000000" }
                        }
                    }
                }
            }
        }
    }
}
