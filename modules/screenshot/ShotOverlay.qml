import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.components
import qs.services
import "Annot.js" as A

// Unified screenshot overlay (Ryoku Linux style).
// Created by a LazyLoader in shell.qml only while ShotState.active, so it costs
// 0 MB outside a screenshot session.
//
// ShotState froze the monitor with grim BEFORE this window existed; we show that
// frame full screen and work on it:
//   · Region      drag anywhere (a plain click picks the window under the cursor)
//   · Window      hover + click a window (rectangles from `niri msg -j windows`)
//   · Fullscreen  the whole monitor
//   · Annotate    brush, arrow, rectangle, text, blur, pixelate; colour, size, undo
//   · Finish      Copy (wl-copy) / Save (~/Pictures/Screenshots) / Edit in Satty
// Copy / Save render the selection + annotations at the frame's real resolution,
// hand the file to scripts/screenshot.sh (shutter sound + notification) and close.
//
// Keys: R W F modes · B A S T X P tools · Ctrl+Z undo · Enter / Ctrl+C copy ·
//       Ctrl+S save · Ctrl+E satty · Esc or right click = cancel.
PanelWindow {
    id: win

    screen: Quickshell.screens.find(s => s.name === ShotState.output) ?? Quickshell.screens[0]

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "black"

    WlrLayershell.namespace: "narcisus-screenshot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property string src: ShotState.frozen === "" ? "" : "file://" + ShotState.frozen
    // Frame pixels per logical pixel (= the monitor's scale). Export renders at this.
    readonly property real k: stage.frameWidth > 0 && width > 0 ? stage.frameWidth / width : 1

    // ── session state ──
    property string mode: "region"     // region | window | fullscreen
    property string tool: ""           // "" (select) | brush | arrow | rect | text | blur | pixel
    property var sel: null             // { x, y, w, h } logical px, or null
    property var hoverWin: null
    property var shapes: []
    property var current: null         // shape being drawn
    property bool dragging: false
    property bool exporting: false
    property string pendingAction: ""

    readonly property var swatches: ["#ef5a5a", "#f0b44c", "#3ecf6e", String(Theme.accent), "#ffffff", "#111111"]
    property string ink: swatches[0]
    property int sizeIx: 1
    readonly property var widths: [3, 5, 9]
    readonly property var textSizes: [18, 26, 38]

    readonly property var tools: [
        { id: "brush", icon: "", tip: "Brush", key: "B" },
        { id: "arrow", icon: "", tip: "Arrow", key: "A", rot: -45 },
        { id: "rect",  icon: "", tip: "Rectangle", key: "S" },
        { id: "text",  icon: "", tip: "Text", key: "T" },
        { id: "blur",  icon: "", tip: "Blur", key: "X" },
        { id: "pixel", icon: "", tip: "Pixelate", key: "P" }
    ]
    readonly property var modes: [
        { id: "region",     icon: "", tip: "Region (drag)", key: "R" },
        { id: "window",     icon: "", tip: "Window", key: "W" },
        { id: "fullscreen", icon: "", tip: "Fullscreen", key: "F" }
    ]

    function full() { return { x: 0, y: 0, w: width, h: height }; }

    function clipRect(r) {
        const x = Math.max(0, r.x), y = Math.max(0, r.y);
        return {
            x: x, y: y,
            w: Math.max(0, Math.min(width, r.x + r.w) - x),
            h: Math.max(0, Math.min(height, r.y + r.h) - y)
        };
    }

    function rectOf(x1, y1, x2, y2) {
        return clipRect({ x: Math.min(x1, x2), y: Math.min(y1, y2), w: Math.abs(x2 - x1), h: Math.abs(y2 - y1) });
    }

    function setMode(m) {
        commitText();
        mode = m;
        tool = "";
        hoverWin = null;
        if (m === "fullscreen") sel = full();
        else if (m === "window") {
            const f = ShotState.windows.find(w => w.focused) ?? null;
            sel = f ? clipRect(f) : null;
        } else sel = null;
    }

    function setTool(t) {
        commitText();
        tool = tool === t ? "" : t;
    }

    function undo() {
        if (editing) { cancelText(); return; }
        if (shapes.length > 0) shapes = shapes.slice(0, -1);
    }

    // ── text tool ──
    property bool editing: false

    function startText(x, y) {
        const size = textSizes[sizeIx];
        editor.text = "";
        editor.x = x;
        editor.y = y - size / 2;
        editing = true;
        editor.forceActiveFocus();
    }

    function commitText() {
        if (!editing) return;
        const t = editor.text;
        if (t.trim() !== "")
            shapes = shapes.concat([{ type: "text", color: ink, size: textSizes[sizeIx], x: editor.x, y: editor.y, text: t }]);
        cancelText();
    }

    function cancelText() {
        editing = false;
        editor.text = "";
        keys.forceActiveFocus();
    }

    // ── finish ──
    function act(action) {
        if (exporting) return;
        commitText();
        if (!sel || sel.w < 2 || sel.h < 2) sel = full();
        pendingAction = action;
        exporting = true;   // exporter Loader below renders, then grab()
    }

    function grab() {
        const it = exporter.item;
        if (!it || it.grabbed) return;
        it.grabbed = true;
        const path = ShotState.newResult();
        const size = Qt.size(Math.max(1, Math.round(sel.w * k)), Math.max(1, Math.round(sel.h * k)));
        const ok = it.grabToImage(r => {
            const action = win.pendingAction;
            // Deferred: finishing destroys this window, not from inside its own callback.
            if (r.saveToFile(path)) Qt.callLater(() => ShotState.finish(action, path));
            else Qt.callLater(() => ShotState.fail("Could not write the screenshot"));
        }, size);
        if (!ok) Qt.callLater(() => ShotState.fail("Could not render the screenshot"));
    }

    Component.onCompleted: {
        setMode(ShotState.mode);
        keys.forceActiveFocus();
    }

    // ── the frame + annotations (used on screen AND for the export) ──
    component Layers: Item {
        id: layers

        property string src: ""
        property var shapes: []
        readonly property real frameWidth: base.implicitWidth
        signal painted()

        onShapesChanged: cv.requestPaint()

        Image {
            id: base
            anchors.fill: parent
            source: layers.src
            asynchronous: false
            // No pixmap cache: the frame is gone from RAM as soon as the overlay closes.
            cache: false
            smooth: true
            fillMode: Image.Stretch
        }

        // Blur / pixelate: the frame decoded tiny (1 px per block) and stretched back,
        // nearest-neighbour for pixelate, bilinear for blur. Under the strokes.
        Repeater {
            model: layers.shapes.filter(s => s.type === "blur" || s.type === "pixel")

            delegate: Item {
                id: patch
                required property var modelData
                readonly property real block: modelData.type === "pixel" ? 12 : 22

                x: modelData.x
                y: modelData.y
                width: modelData.w
                height: modelData.h
                clip: true

                Image {
                    x: -patch.x
                    y: -patch.y
                    width: layers.width
                    height: layers.height
                    source: layers.src
                    asynchronous: false
                    cache: false
                    smooth: patch.modelData.type === "blur"
                    sourceSize: Qt.size(Math.max(1, Math.round(layers.width / patch.block)),
                                        Math.max(1, Math.round(layers.height / patch.block)))
                }
            }
        }

        Canvas {
            id: cv
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                A.paint(ctx, layers.shapes, Theme.font);
            }
            onPainted: layers.painted()
        }
    }

    // ── dock pieces ──
    component Sep: Rectangle {
        width: 1
        height: 22
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: Theme.border
    }

    component DockBtn: Rectangle {
        id: btn

        property string icon: ""
        property real iconRotation: 0
        property string label: ""
        property string tip: ""
        property bool active: false
        property bool primary: false
        signal clicked()

        readonly property bool hovered: hh.hovered

        implicitWidth: label === "" ? 36 : content.implicitWidth + 24
        implicitHeight: 36
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        radius: 11
        opacity: enabled ? 1 : 0.35
        color: primary ? (hovered ? Theme.accentSoft : Theme.accent)
            : active ? Theme.accentBg
            : hovered ? Theme.surfaceHi : "transparent"
        border.width: active && !primary ? 1 : 0
        border.color: Theme.accent

        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: 7

            Txt {
                visible: btn.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: btn.icon
                rotation: btn.iconRotation
                font.pixelSize: Theme.iconSize
                color: btn.primary ? Theme.inkOnAccent : btn.active ? Theme.accentText : Theme.text
            }
            Txt {
                visible: btn.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: btn.label
                font.bold: true
                color: btn.primary ? Theme.inkOnAccent : Theme.text
            }
        }

        HoverHandler { id: hh }
        TapHandler { onTapped: btn.clicked() }

        // Tooltip
        Rectangle {
            visible: btn.hovered && btn.tip !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 10
            width: tipText.implicitWidth + 14
            height: 24
            radius: 7
            color: Theme.ground
            border.width: 1
            border.color: Theme.border
            z: 10

            Txt {
                id: tipText
                anchors.centerIn: parent
                text: btn.tip
                font.pixelSize: Theme.fontSmall
            }
        }
    }

    // Export copy: the selection only, rendered off the visible stack (it sits
    // behind the on-screen frame) and grabbed at the frame's real resolution.
    Loader {
        id: exporter
        z: -1
        active: win.exporting
        sourceComponent: Item {
            property bool grabbed: false
            width: win.sel.w
            height: win.sel.h
            clip: true

            Layers {
                x: -win.sel.x
                y: -win.sel.y
                width: win.width
                height: win.height
                src: win.src
                shapes: win.shapes
                onPainted: Qt.callLater(win.grab)
            }

            // Safety net if the canvas never reports a paint.
            Timer {
                running: true
                interval: 600
                onTriggered: win.grab()
            }
        }
    }

    FocusScope {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier;
            if (e.key === Qt.Key_Escape) Qt.callLater(ShotState.end);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (ctrl && e.key === Qt.Key_C)) win.act("copy");
            else if (ctrl && e.key === Qt.Key_S) win.act("save");
            else if (ctrl && e.key === Qt.Key_E) win.act("satty");
            else if (ctrl && e.key === Qt.Key_Z) win.undo();
            else if (ctrl) return;
            else if (e.key === Qt.Key_R) win.setMode("region");
            else if (e.key === Qt.Key_W) win.setMode("window");
            else if (e.key === Qt.Key_F) win.setMode("fullscreen");
            else if (e.key === Qt.Key_B) win.setTool("brush");
            else if (e.key === Qt.Key_A) win.setTool("arrow");
            else if (e.key === Qt.Key_S) win.setTool("rect");
            else if (e.key === Qt.Key_T) win.setTool("text");
            else if (e.key === Qt.Key_X) win.setTool("blur");
            else if (e.key === Qt.Key_P) win.setTool("pixel");
            else if (e.key === Qt.Key_Z) win.undo();
            else return;
            e.accepted = true;
        }

        // ── frozen frame + committed annotations ──
        Layers {
            id: stage
            anchors.fill: parent
            src: win.src
            shapes: win.shapes
        }

        // Shape being drawn right now (cheap: only this one is repainted while dragging).
        Canvas {
            id: live
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const c = win.current;
                if (c && c.type !== "blur" && c.type !== "pixel") A.paint(ctx, [c], Theme.font);
            }
        }

        // Blur / pixelate preview while dragging.
        Rectangle {
            readonly property var c: win.current
            visible: !!c && (c.type === "blur" || c.type === "pixel")
            x: c ? Math.min(c.x1, c.x2) : 0
            y: c ? Math.min(c.y1, c.y2) : 0
            width: c ? Math.abs(c.x2 - c.x1) : 0
            height: c ? Math.abs(c.y2 - c.y1) : 0
            color: Qt.rgba(1, 1, 1, 0.12)
            border.width: 1
            border.color: Theme.accent
        }

        // ── dim everything outside the selection ──
        readonly property color dim: Qt.rgba(0, 0, 0, 0.5)

        Rectangle {
            visible: !win.sel
            anchors.fill: parent
            color: keys.dim
        }
        Item {
            visible: !!win.sel
            anchors.fill: parent
            readonly property var s: win.sel ?? { x: 0, y: 0, w: 0, h: 0 }

            Rectangle { x: 0; y: 0; width: parent.width; height: parent.s.y; color: keys.dim }
            Rectangle { x: 0; y: parent.s.y + parent.s.h; width: parent.width; height: parent.height - y; color: keys.dim }
            Rectangle { x: 0; y: parent.s.y; width: parent.s.x; height: parent.s.h; color: keys.dim }
            Rectangle { x: parent.s.x + parent.s.w; y: parent.s.y; width: parent.width - x; height: parent.s.h; color: keys.dim }
        }

        // Window under the cursor (window mode).
        Rectangle {
            readonly property var w: win.hoverWin
            visible: !!w && win.tool === "" && win.mode === "window"
                && !(win.sel && w && win.sel.x === Math.max(0, w.x) && win.sel.y === Math.max(0, w.y))
            x: w ? w.x : 0
            y: w ? w.y : 0
            width: w ? w.w : 0
            height: w ? w.h : 0
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
            border.width: 2
            border.color: Theme.accentSoft
            radius: 12

            Rectangle {
                visible: parent.w && (parent.w.appId !== "" || parent.w.title !== "")
                anchors.left: parent.left
                anchors.bottom: parent.top
                anchors.bottomMargin: 6
                width: winLabel.implicitWidth + 16
                height: 24
                radius: 8
                color: Theme.ground
                border.width: 1
                border.color: Theme.border

                Txt {
                    id: winLabel
                    anchors.centerIn: parent
                    text: parent.parent.w ? (parent.parent.w.appId || parent.parent.w.title) : ""
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }
        }

        // Selection frame + size badge.
        Item {
            visible: !!win.sel
            x: win.sel ? win.sel.x : 0
            y: win.sel ? win.sel.y : 0
            width: win.sel ? win.sel.w : 0
            height: win.sel ? win.sel.h : 0

            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                color: "transparent"
                border.width: 2
                border.color: Theme.accent
            }

            Repeater {
                model: 4
                delegate: Rectangle {
                    required property int index
                    width: 8
                    height: 8
                    radius: 2
                    color: Theme.accent
                    x: (index % 2 === 0 ? 0 : parent.width) - 4
                    y: (index < 2 ? 0 : parent.height) - 4
                }
            }

            Rectangle {
                // Inside the frame when there is no room above it.
                y: parent.y > 30 ? -height - 8 : 8
                x: 0
                width: sizeLabel.implicitWidth + 16
                height: 24
                radius: 8
                color: Theme.ground
                border.width: 1
                border.color: Theme.border

                Txt {
                    id: sizeLabel
                    anchors.centerIn: parent
                    text: win.sel ? Math.round(win.sel.w * win.k) + " × " + Math.round(win.sel.h * win.k) : ""
                    font.pixelSize: Theme.fontSmall
                    font.bold: true
                }
            }
        }

        // ── pointer: select / draw ──
        MouseArea {
            id: pointer
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: win.tool === "text" ? Qt.IBeamCursor
                : win.tool === "" && win.mode === "window" ? Qt.PointingHandCursor
                : Qt.CrossCursor

            property real px: 0
            property real py: 0
            property bool moved: false

            onPressed: e => {
                if (e.button === Qt.RightButton) { Qt.callLater(ShotState.end); return; }
                win.commitText();
                px = e.x;
                py = e.y;
                moved = false;
                win.dragging = true;
                if (win.tool === "text") {
                    win.startText(e.x, e.y);
                    win.dragging = false;
                } else if (win.tool === "brush") {
                    win.current = { type: "brush", color: win.ink, width: win.widths[win.sizeIx], pts: [{ x: e.x, y: e.y }] };
                    live.requestPaint();
                } else if (win.tool !== "") {
                    win.current = { type: win.tool, color: win.ink, width: win.widths[win.sizeIx], x1: e.x, y1: e.y, x2: e.x, y2: e.y };
                }
            }

            onPositionChanged: e => {
                if (!pressed) {
                    if (win.tool === "" && win.mode === "window")
                        win.hoverWin = ShotState.windowAt(e.x, e.y);
                    return;
                }
                if (Math.abs(e.x - px) > 4 || Math.abs(e.y - py) > 4) moved = true;
                const c = win.current;
                if (win.tool === "") {
                    if (!moved) return;
                    if (win.mode !== "region") { win.mode = "region"; win.hoverWin = null; }
                    win.sel = win.rectOf(px, py, e.x, e.y);
                } else if (c && c.type === "brush") {
                    const last = c.pts[c.pts.length - 1];
                    if (Math.abs(e.x - last.x) + Math.abs(e.y - last.y) < 2) return;
                    c.pts.push({ x: e.x, y: e.y });
                    live.requestPaint();
                } else if (c) {
                    win.current = Object.assign({}, c, { x2: e.x, y2: e.y });
                    live.requestPaint();
                }
            }

            onReleased: e => {
                if (e.button === Qt.RightButton) return;
                win.dragging = false;
                const c = win.current;
                if (win.tool === "") {
                    // A click (no drag) picks the window under it, in region or window mode.
                    if (!moved && win.mode !== "fullscreen") {
                        const w = ShotState.windowAt(e.x, e.y);
                        if (w) win.sel = win.clipRect(w);
                    }
                    return;
                }
                if (!c) return;
                win.current = null;
                live.requestPaint();
                if (c.type === "brush") {
                    win.shapes = win.shapes.concat([c]);
                } else if (c.type === "blur" || c.type === "pixel") {
                    const r = win.rectOf(c.x1, c.y1, c.x2, c.y2);
                    if (r.w > 3 && r.h > 3) win.shapes = win.shapes.concat([{ type: c.type, x: r.x, y: r.y, w: r.w, h: r.h }]);
                } else if (Math.abs(c.x2 - c.x1) + Math.abs(c.y2 - c.y1) > 4) {
                    win.shapes = win.shapes.concat([c]);
                }
            }
        }

        // ── text being typed ──
        Rectangle {
            visible: win.editing
            x: editor.x - 4
            y: editor.y - 2
            width: Math.max(40, editor.contentWidth) + 8
            height: editor.contentHeight + 4
            color: "transparent"
            radius: 4
            border.width: 1
            border.color: Theme.accent
        }
        TextInput {
            id: editor
            visible: win.editing
            color: win.ink
            font.family: Theme.font
            font.bold: true
            font.pixelSize: win.textSizes[win.sizeIx]
            selectByMouse: true
            onAccepted: win.commitText()
            Keys.onEscapePressed: win.cancelText()
        }

        // ── hint at the top ──
        Rectangle {
            readonly property string msg: win.tool === "text" ? "Click to place text · Enter to keep it"
                : win.tool !== "" ? (win.tools.find(t => t.id === win.tool)?.tip ?? "") + " · drag on the picture"
                : win.mode === "window" ? "Click a window · drag for a region"
                : !win.sel ? "Drag to select · click a window · Esc or right click to cancel"
                : ""
            visible: msg !== "" && !win.dragging
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Theme.px(18)
            scale: Theme.uiScale
            transformOrigin: Item.Top
            width: hintText.implicitWidth + 28
            height: 30
            radius: 15
            color: Theme.ground
            border.width: 1
            border.color: Theme.border

            Txt {
                id: hintText
                anchors.centerIn: parent
                text: parent.msg
                color: Theme.textDim
                font.pixelSize: Theme.fontSmall
            }
        }

        // ── floating dock ──
        Rectangle {
            id: dock

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.px(22)
            scale: Theme.uiScale
            transformOrigin: Item.Bottom

            width: row.implicitWidth + 16
            height: 52
            radius: 18
            color: Theme.ground
            border.width: 1
            border.color: Theme.border
            // Out of the way while dragging a selection or drawing.
            opacity: win.dragging ? 0.12 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            // Clicks on the dock never reach the picture.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 4

                // Capture mode
                Repeater {
                    model: win.modes
                    delegate: DockBtn {
                        required property var modelData
                        icon: modelData.icon
                        tip: modelData.tip + "   " + modelData.key
                        active: win.mode === modelData.id && win.tool === ""
                        onClicked: win.setMode(modelData.id)
                    }
                }

                Sep {}

                // Annotation tools
                Repeater {
                    model: win.tools
                    delegate: DockBtn {
                        required property var modelData
                        icon: modelData.icon
                        iconRotation: modelData.rot ?? 0
                        tip: modelData.tip + "   " + modelData.key
                        active: win.tool === modelData.id
                        onClicked: win.setTool(modelData.id)
                    }
                }

                Sep {}

                // Colours
                Repeater {
                    model: win.swatches
                    delegate: Rectangle {
                        required property string modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22
                        height: 22
                        radius: 11
                        color: "transparent"
                        border.width: 2
                        border.color: win.ink === modelData ? Theme.text : "transparent"

                        Rectangle {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            radius: 7
                            color: parent.modelData
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.25)
                        }
                        TapHandler { onTapped: win.ink = parent.modelData }
                    }
                }

                // Stroke / text size: cycles small · medium · large.
                DockBtn {
                    tip: ["Thin", "Medium", "Thick"][win.sizeIx] + " stroke"
                    onClicked: win.sizeIx = (win.sizeIx + 1) % win.widths.length

                    Rectangle {
                        anchors.centerIn: parent
                        width: 6 + win.sizeIx * 5
                        height: width
                        radius: width / 2
                        color: win.ink
                    }
                }

                DockBtn {
                    icon: ""
                    tip: "Undo   Ctrl+Z"
                    enabled: win.shapes.length > 0 || win.editing
                    onClicked: win.undo()
                }

                Sep {}

                // Finish
                DockBtn {
                    icon: ""
                    tip: "Edit in Satty   Ctrl+E"
                    onClicked: win.act("satty")
                }
                DockBtn {
                    icon: ""
                    label: "Save"
                    tip: "~/Pictures/Screenshots   Ctrl+S"
                    onClicked: win.act("save")
                }
                DockBtn {
                    icon: ""
                    label: "Copy"
                    tip: "Clipboard   Enter"
                    primary: true
                    onClicked: win.act("copy")
                }
                DockBtn {
                    icon: ""
                    tip: "Cancel   Esc"
                    onClicked: Qt.callLater(ShotState.end)
                }
            }
        }
    }
}
