pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// 10-band equalizer for the whole system (PipeWire filter-chain).
// The actual DSP is a PipeWire module (~/.config/pipewire/pipewire.conf.d/narcisus-eq.conf,
// written by scripts/eq-apply.py). This singleton only holds the curve, saves it to
// Prefs, and calls the script when the user changes something. No timers or polling:
// idle cost is zero.
Singleton {
    id: root

    readonly property var freqLabels: ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    readonly property string sinkName: "effect_input.narcisus_eq"
    readonly property string script: Quickshell.shellDir + "/scripts/eq-apply.py"

    readonly property var presetOrder: ["flat", "bass", "treble", "vocal", "pop", "rock", "jazz", "classic"]
    readonly property var presetNames: ({
        flat: "Flat", bass: "Bass", treble: "Treble", vocal: "Vocal",
        pop: "Pop", rock: "Rock", jazz: "Jazz", classic: "Classic"
    })
    //                          31  63  125 250 500 1k  2k  4k  8k  16k
    readonly property var presets: ({
        flat:    [ 0,  0,  0,  0,  0,  0,  0,  0,  0,  0],
        bass:    [ 6,  5,  4,  2,  0,  0,  0,  0,  0,  0],
        treble:  [ 0,  0,  0,  0,  0,  1,  2,  4,  5,  6],
        vocal:   [-2, -2, -1,  1,  3,  3,  2,  1,  0, -1],
        pop:     [-1,  2,  4,  4,  2, -1, -2, -2, -1, -1],
        rock:    [ 5,  4,  2, -1, -2, -1,  1,  3,  4,  5],
        jazz:    [ 3,  2,  1,  2, -2, -2,  0,  1,  2,  3],
        classic: [ 0,  0,  0,  0,  0,  0, -2, -3, -3, -4]
    })

    // Working copy of the curve. Prefs only gets it on commit() (release / pause),
    // so dragging a slider does not rewrite settings.json on every pixel.
    property var bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property bool dirty: false

    // PipeWire has to restart once before the new sink exists.
    property bool needsRestart: false
    property string lastError: ""

    readonly property bool present: Pipewire.nodes.values.some(n => n.name === root.sinkName)
    readonly property bool active: Pipewire.defaultAudioSink?.name === root.sinkName

    // Name of the preset the curve equals right now, or "custom".
    readonly property string preset: {
        for (const id of root.presetOrder) {
            if (root.presets[id].every((v, i) => v === root.bands[i])) return id;
        }
        return "custom";
    }

    Component.onCompleted: {
        const s = Prefs.eqBands ?? [];
        root.bands = Array.from({ length: 10 }, (_, i) => Math.max(-12, Math.min(12, Number(s[i]) || 0)));
    }

    function setBand(i, v) {
        const n = Math.max(-12, Math.min(12, Math.round(v)));
        if (n === root.bands[i]) return;
        const b = root.bands.slice();
        b[i] = n;
        root.bands = b;
        root.dirty = true;
        applyTimer.restart();
        commitTimer.restart();
    }

    function commit() {
        commitTimer.stop();
        Prefs.eqBands = root.bands.slice();
        Prefs.eqPreset = root.preset;
        root.dirty = false;
    }

    function setPreset(id) {
        if (!root.presets[id]) return;
        root.bands = root.presets[id].slice();
        commit();
        applyTimer.restart();
    }

    function reset() { setPreset("flat"); }

    // Turn the EQ output on/off (default sink). The first time, the sink does not
    // exist yet: the config gets written and the user is asked to restart PipeWire.
    function setActive(on) {
        if (on && !root.present) {
            queue(["apply"].concat(root.bands.map(String)));
            root.wantEnable = true;
            return;
        }
        queue([on ? "enable" : "disable"]);
    }

    function restartPipewire() {
        restartProc.running = true;
    }

    // ── process plumbing ──
    property bool wantEnable: false
    property var pending: []

    function queue(args) {
        root.pending = root.pending.concat([args]);
        next();
    }

    function next() {
        if (proc.running || root.pending.length === 0) return;
        const args = root.pending[0];
        root.pending = root.pending.slice(1);
        proc.command = ["python3", root.script].concat(args);
        proc.running = true;
    }

    function handle(out) {
        if (out === "restart") {
            root.needsRestart = true;
            root.lastError = "";
        } else if (out.startsWith("error")) {
            root.lastError = out.replace(/^error:?\s*/, "");
        } else {
            root.needsRestart = false;
            root.lastError = "";
        }
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: root.handle(text.trim())
        }
        onExited: root.next()
    }

    Process {
        id: restartProc
        command: ["systemctl", "--user", "restart", "pipewire", "pipewire-pulse", "wireplumber"]
        onExited: afterRestart.start()
    }

    // Give PipeWire a moment to bring the new sink up, then use it.
    Timer {
        id: afterRestart
        interval: 2000
        onTriggered: {
            root.needsRestart = false;
            if (root.wantEnable) {
                root.wantEnable = false;
                root.queue(["enable"]);
            }
        }
    }

    // Live preview while dragging: gains are pushed at most every 150 ms.
    Timer {
        id: applyTimer
        interval: 150
        onTriggered: root.queue(["apply"].concat(root.bands.map(String)))
    }

    // Save to Prefs after the user stops touching sliders (wheel, keyboard).
    Timer {
        id: commitTimer
        interval: 800
        onTriggered: root.commit()
    }
}
