import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import qs.config
import qs.components
import qs.services
import qs.modules.bar
import qs.modules.island.dash

// Dashboard / control centre (second click).
//   header : clock + top-row buttons (left) ... top-row buttons + battery (right)
//   body   : a grid of blocks, Prefs.ccCols x Prefs.ccRows (services/DashLayout.qml)
// Arrange mode (pencil in the header, or Settings > Control Centre > Edit):
// the grid shows its cells; drag a block to move it (onto another block = swap,
// onto a busy cell = nearest free spot), pull the corner or scroll
// to resize it (Shift+scroll = width), × takes it off, the tray puts it back.
// Esc leaves arrange mode first, then folds the island back to peek.
// Loaded by Island.qml only in "dashboard" mode, so it costs nothing otherwise.
Item {
    id: root

    readonly property int gap: DashLayout.gap
    readonly property int stepX: DashLayout.cellW + gap
    readonly property int stepY: DashLayout.cellH + gap
    readonly property bool arranging: DashLayout.arranging

    width: Math.max(DashLayout.gridW, header.needed, arranging ? toolbar.implicitWidth : 0)
    height: header.height + 12
        + (arranging ? toolbar.height + 12 : 0)
        + grid.height
        + (arranging ? tray.height + 12 : 0)
    focus: true

    Keys.onEscapePressed: e => {
        if (DashLayout.arranging) DashLayout.arranging = false;
        else e.accepted = false;   // Island.qml: back to peek
    }

    readonly property PwNode sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDevice: Bluetooth.devices.values.find(d => d.connected) ?? null

    // Power button waiting for its second (confirming) click.
    property string armed: ""

    // State without an event source is read once, when the dashboard opens.
    Component.onCompleted: SysState.refresh()
    // Arrange mode only lives as long as the dashboard is on screen.
    Component.onDestruction: DashLayout.arranging = false

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ── top-row actions ──
    readonly property var appPage: ({ calendar: 0, notes: 1, calc: 2, games: 3, pet: 4, camera: 5 })

    function act(id) {
        const b = DashLayout.buttons[id];
        if (!b) return;
        if (b.confirm && armed !== id) { armed = id; return; }
        armed = "";
        if (id === "keys" || id === "packages") IslandState.mode = id;
        // Unified screenshot overlay: from THIS button the island folds first (true), then the screen freezes.
        // A keybind (Print, Mod+Shift+S) leaves the island open instead.
        else if (id === "screenshot") ShotState.begin("region", true);
        else if (appPage[id] !== undefined) IslandState.openApp(appPage[id]);
        else if (id === "night") SysState.toggleNight();
        else if (id === "silent") SysState.toggleDnd();
        else if (id === "awake") IdleState.toggleKeepAwake();
        else if (id === "settings") { IslandState.closeRequested(); Prefs.windowOpen = true; }
        else { IslandState.closeRequested(); SysState[id](); }
    }

    function isOn(id) {
        return id === "night" ? SysState.night : id === "silent" ? SysState.dnd
            : id === "awake" ? IdleState.keepAwake : false;
    }

    component TopButton: IconButton {
        id: tb
        required property string modelData
        property Item dash
        readonly property bool isArmed: dash.armed === modelData

        implicitWidth: Theme.controlSize
        implicitHeight: Theme.controlSize
        icon: DashLayout.buttons[modelData].icon
        color: isArmed ? Theme.bad : tbHover.hovered ? Theme.surfaceHi : "transparent"
        iconColor: isArmed ? "#ffffff" : dash.isOn(modelData) ? Theme.accentText : Theme.textDim

        // Moving away cancels a pending confirmation.
        HoverHandler {
            id: tbHover
            onHoveredChanged: if (!hovered && tb.isArmed) tb.dash.armed = ""
        }
        onClicked: dash.act(modelData)
    }

    // ── header ──
    Item {
        id: header
        width: parent.width
        height: Theme.headerHeight
        readonly property real needed: left.implicitWidth + right.implicitWidth + 32

        Row {
            id: left
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(clock.date, "HH:mm")
                font.pixelSize: 24
                font.bold: true
            }
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatDateTime(clock.date, "ddd, d MMM")
                color: Theme.textDim
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Repeater {
                    model: DashLayout.topLeft
                    delegate: TopButton { dash: root }
                }
            }
        }

        Row {
            id: right
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Repeater {
                model: DashLayout.topRight
                delegate: TopButton { dash: root }
            }

            IconButton {
                id: editBtn
                implicitWidth: Theme.controlSize
                implicitHeight: Theme.controlSize
                icon: "\uf040"   // pencil
                color: root.arranging ? Theme.accentBg : editHover.hovered ? Theme.surfaceHi : "transparent"
                iconColor: root.arranging ? Theme.accentText : Theme.textDim

                HoverHandler { id: editHover }
                onClicked: DashLayout.arranging = !DashLayout.arranging
            }

            Battery {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 6
                rightPadding: 6
            }
        }
    }

    // ── arrange toolbar ──
    Row {
        id: toolbar
        visible: root.arranging
        anchors.top: header.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        height: 30
        spacing: 6

        Txt { text: "Columns"; color: Theme.textDim; height: 30 }
        Button { text: "−"; enabled: DashLayout.cols > DashLayout.minCols; onClicked: DashLayout.setCols(DashLayout.cols - 1) }
        Txt { text: DashLayout.cols; font.bold: true; height: 30; width: 14; horizontalAlignment: Text.AlignHCenter }
        Button { text: "+"; enabled: DashLayout.cols < DashLayout.maxCols; onClicked: DashLayout.setCols(DashLayout.cols + 1) }
        Item { width: 10; height: 1 }
        Txt { text: "Rows"; color: Theme.textDim; height: 30 }
        Button { text: "−"; enabled: DashLayout.rows > DashLayout.minRows; onClicked: DashLayout.setRows(DashLayout.rows - 1) }
        Txt { text: DashLayout.rows; font.bold: true; height: 30; width: 14; horizontalAlignment: Text.AlignHCenter }
        Button { text: "+"; enabled: DashLayout.rows < DashLayout.maxRows; onClicked: DashLayout.setRows(DashLayout.rows + 1) }
        Item { width: 10; height: 1 }
        Button { text: "Default layout"; onClicked: DashLayout.restore() }
        Button { text: "Done"; primary: true; onClicked: DashLayout.arranging = false }
    }

    // ── the grid ──
    Item {
        id: grid
        anchors.top: root.arranging ? toolbar.bottom : header.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: DashLayout.gridW
        height: DashLayout.gridH

        // Where a dragged block would land: { x, y, w, h, ok } in cells, or null.
        property var preview: null

        // Empty cells, only while arranging (0 items otherwise).
        Repeater {
            model: root.arranging ? DashLayout.cols * DashLayout.rows : 0

            delegate: Rectangle {
                required property int index
                x: (index % DashLayout.cols) * root.stepX
                y: Math.floor(index / DashLayout.cols) * root.stepY
                width: DashLayout.cellW
                height: DashLayout.cellH
                radius: 10
                color: "transparent"
                border.width: 1
                border.color: Theme.surfaceHi
            }
        }

        // Drop preview
        Rectangle {
            visible: grid.preview !== null
            x: (grid.preview?.x ?? 0) * root.stepX
            y: (grid.preview?.y ?? 0) * root.stepY
            width: DashLayout.span(grid.preview?.w ?? 1, DashLayout.cellW)
            height: DashLayout.span(grid.preview?.h ?? 1, DashLayout.cellH)
            radius: 14
            color: grid.preview?.ok ? Theme.accentBg : "#3a1416"
            border.width: 1
            border.color: grid.preview?.ok ? Theme.accent : Theme.bad
            opacity: 0.85
            z: 2.5   // over resting blocks (2), under the dragged one (3)
        }

        Repeater {
            model: DashLayout.layout

            delegate: Item {
                id: block
                required property var modelData

                // Live offset while dragging / resizing (pixels).
                property real dx: 0
                property real dy: 0
                property real dw: 0
                property real dh: 0

                x: modelData.x * root.stepX + dx
                y: modelData.y * root.stepY + dy
                width: DashLayout.span(modelData.w, DashLayout.cellW) + dw
                height: DashLayout.span(modelData.h, DashLayout.cellH) + dh
                z: dx !== 0 || dy !== 0 || dw !== 0 || dh !== 0 ? 3 : 2

                Loader {
                    anchors.fill: parent
                    enabled: !root.arranging
                    sourceComponent: root.comps[block.modelData.id] ?? null
                }

                // ── arrange overlay ──
                Loader {
                    anchors.fill: parent
                    active: root.arranging
                    sourceComponent: Rectangle {
                        radius: 14
                        color: "#66000000"
                        border.width: 1
                        border.color: Theme.accentSoft

                        function cell(px, step, max) {
                            return Math.max(0, Math.min(max, Math.round(px / step)));
                        }

                        // Drag = move
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            preventStealing: true
                            property point start

                            onPressed: e => start = mapToItem(grid, e.x, e.y)
                            onPositionChanged: e => {
                                const p = mapToItem(grid, e.x, e.y);
                                block.dx = p.x - start.x;
                                block.dy = p.y - start.y;
                                const m = block.modelData;
                                const x = parent.cell(m.x * root.stepX + block.dx, root.stepX, DashLayout.cols - m.w);
                                const y = parent.cell(m.y * root.stepY + block.dy, root.stepY, DashLayout.rows - m.h);
                                const d = DashLayout.dropAt(m.id, x, y);
                                // Shows where it REALLY lands (swap / nearest free spot).
                                grid.preview = d ? { x: d.x, y: d.y, w: m.w, h: m.h, ok: true }
                                                 : { x: x, y: y, w: m.w, h: m.h, ok: false };
                            }
                            onReleased: {
                                const pv = grid.preview, id = block.modelData.id;
                                block.dx = 0; block.dy = 0;
                                grid.preview = null;
                                if (pv && pv.ok) Qt.callLater(() => DashLayout.move(id, pv.x, pv.y));
                            }
                            onWheel: e => {
                                const m = block.modelData;
                                const d = e.angleDelta.y > 0 ? 1 : -1;
                                if (e.modifiers & Qt.ShiftModifier) DashLayout.resize(m.id, m.w + d, m.h);
                                else DashLayout.resize(m.id, m.w, m.h + d);
                            }
                        }

                        // Name
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Txt { text: DashLayout.blocks[block.modelData.id].icon; color: Theme.accentText }
                            Txt {
                                text: DashLayout.blocks[block.modelData.id].name
                                    + "  " + block.modelData.w + "×" + block.modelData.h
                                font.bold: true
                            }
                        }

                        // × = take it off the grid
                        IconButton {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 4
                            icon: ""
                            color: Theme.surfaceHi
                            onClicked: {
                                const id = block.modelData.id;
                                Qt.callLater(() => DashLayout.remove(id));
                            }
                        }

                        // Corner = resize
                        Rectangle {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 3
                            width: 16
                            height: 16
                            radius: 5
                            color: Theme.accent

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.SizeFDiagCursor
                                preventStealing: true
                                property point start

                                onPressed: e => start = mapToItem(grid, e.x, e.y)
                                onPositionChanged: e => {
                                    const p = mapToItem(grid, e.x, e.y);
                                    const m = block.modelData;
                                    block.dw = Math.max(DashLayout.cellW - DashLayout.span(m.w, DashLayout.cellW), p.x - start.x);
                                    block.dh = Math.max(DashLayout.cellH - DashLayout.span(m.h, DashLayout.cellH), p.y - start.y);
                                    const w = Math.max(1, Math.round((DashLayout.span(m.w, DashLayout.cellW) + block.dw + root.gap) / root.stepX));
                                    const h = Math.max(1, Math.round((DashLayout.span(m.h, DashLayout.cellH) + block.dh + root.gap) / root.stepY));
                                    const meta = DashLayout.blocks[m.id];
                                    const okSize = w >= (meta.minW || 1) && h >= (meta.minH || 1)
                                        && (!meta.maxW || w <= meta.maxW) && (!meta.maxH || h <= meta.maxH);
                                    grid.preview = { x: m.x, y: m.y, w: w, h: h,
                                        ok: okSize && DashLayout.canPlace(m.id, m.x, m.y, w, h) };
                                }
                                onReleased: {
                                    const pv = grid.preview, id = block.modelData.id;
                                    block.dw = 0; block.dh = 0;
                                    grid.preview = null;
                                    if (pv && pv.ok) Qt.callLater(() => DashLayout.resize(id, pv.w, pv.h));
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── tray: blocks not on the grid (arrange mode) ──
    Flow {
        id: tray
        visible: root.arranging
        anchors.top: grid.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        height: Math.max(30, implicitHeight)
        spacing: 6

        Txt {
            visible: DashLayout.hidden.length === 0
            height: 30
            text: "Every block is on the grid. × takes one off."
            color: Theme.textDim
            font.pixelSize: 11
        }

        Repeater {
            model: DashLayout.hidden
            delegate: Button {
                required property string modelData
                icon: DashLayout.blocks[modelData].icon
                text: DashLayout.blocks[modelData].name
                onClicked: {
                    const id = modelData;
                    if (!DashLayout.add(id)) hint.text = "No room for " + DashLayout.blocks[id].name + ": free some cells first.";
                }
            }
        }

        Txt { id: hint; height: 30; color: Theme.warn; font.pixelSize: 11; text: "" }
    }

    // ── blocks ──
    // Each block fills the cell rectangle the grid gives it (Loader size).
    readonly property var comps: ({
        toggles: cToggles, brightness: cBrightness, volume: cVolume, media: cMedia,
        weather: cWeather, calendar: cCalendar, appearance: cAppearance,
        notifications: cNotifications, greeting: cGreeting
    })

    Component {
        id: cToggles

        // One tile per cell: a 2x3 block shows 6 tiles, a 1x2 block shows 2.
        Grid {
            id: tiles
            readonly property int cap: Math.max(1, Math.round((width + root.gap) / root.stepX))
                                     * Math.max(1, Math.round((height + root.gap) / root.stepY))
            columns: Math.max(1, Math.round((width + root.gap) / root.stepX))
            spacing: root.gap

            ToggleTile {
                visible: 0 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Wi-Fi"
                active: Network.wifiEnabled
                subtitle: !Network.wifiEnabled ? "Off"
                    : Network.type === "wifi" ? Network.name : "On"
                chevron: true
                onToggled: Network.setWifi(!Network.wifiEnabled)
                onSecondary: {
                    IslandState.closeRequested();
                    Network.openSettings();
                }
            }
            ToggleTile {
                visible: 1 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Bluetooth"
                active: root.bt?.enabled ?? false
                subtitle: !root.bt ? "Unavailable"
                    : !root.bt.enabled ? "Off"
                    : root.btDevice ? root.btDevice.name : "On"
                chevron: true
                onToggled: if (root.bt) root.bt.enabled = !root.bt.enabled
                onSecondary: {
                    IslandState.closeRequested();
                    Quickshell.execDetached(["blueman-manager"]);
                }
            }
            ToggleTile {
                visible: 2 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Airplane"
                active: !Network.wifiEnabled && !(root.bt?.enabled ?? false)
                subtitle: active ? "On" : "Off"
                onToggled: SysState.toggleAirplane()
            }
            ToggleTile {
                visible: 3 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Night light"
                active: SysState.night
                subtitle: active ? "3500 K" : "Off"
                onToggled: SysState.toggleNight()
            }
            ToggleTile {
                visible: 4 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Silent"
                active: SysState.dnd
                subtitle: active ? "Do not disturb" : "Off"
                onToggled: SysState.toggleDnd()
            }
            ToggleTile {
                visible: 5 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: ""
                title: "Power"
                active: SysState.profile !== "" && SysState.profile !== "balanced"
                subtitle: SysState.profileBusy ? "Switching…" : SysState.profileLabel
                onToggled: SysState.cycleProfile()
            }
            ToggleTile {
                visible: 6 < tiles.cap
                width: DashLayout.cellW; height: DashLayout.cellH
                icon: "\uf0f4"   // coffee
                title: "Keep awake"
                active: IdleState.keepAwake
                subtitle: active ? IdleState.limitLabel : "Off"
                onToggled: IdleState.toggleKeepAwake()
            }
        }
    }

    Component {
        id: cBrightness

        Item {
            SliderBar {
                visible: SysState.brightness >= 0
                anchors.centerIn: parent
                width: parent.width
                icon: ""
                value: SysState.brightness / 100
                // Never go to 0%: the screen would turn black.
                onMoved: v => SysState.setBrightness(Math.max(1, Math.round(v * 100)))
            }
            Txt {
                visible: SysState.brightness < 0
                anchors.centerIn: parent
                text: "No backlight"
                color: Theme.textMuted
                font.pixelSize: 11
            }
        }
    }

    Component {
        id: cVolume

        Item {
            SliderBar {
                anchors.centerIn: parent
                width: parent.width
                icon: root.sink?.audio?.muted ? "" : ""
                value: root.sink?.audio?.volume ?? 0
                onMoved: v => {
                    if (!root.sink?.ready) return;
                    root.sink.audio.muted = false;
                    root.sink.audio.volume = v;
                }
            }
        }
    }

    Component { id: cMedia; MediaCard {} }
    Component { id: cWeather; WeatherCard {} }
    Component { id: cAppearance; AppearanceCard {} }
    Component { id: cNotifications; NotificationsCard {} }
    Component { id: cGreeting; GreetingCard {} }

    Component {
        id: cCalendar

        Card {
            clip: true

            Calendar {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 10
                width: parent.width - 20
                // The old fixed card (238 px) used 25; scale with the block.
                cellH: Math.max(14, Math.min(32, Math.floor((parent.height - 90) / 6)))
                focus: false
            }
        }
    }
}
