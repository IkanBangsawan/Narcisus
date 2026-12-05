import QtQuick
import qs.config
import qs.components

// Simple calculator. Mouse or keyboard: digits, + - * / ( ) . %,
// Enter = result, Backspace = delete, Delete / c = clear.
Column {
    id: root

    width: 248
    spacing: 10
    focus: true

    property string expr: ""
    property string result: ""

    readonly property var keys: ["C", "(", ")", "÷",
                                 "7", "8", "9", "×",
                                 "4", "5", "6", "−",
                                 "1", "2", "3", "+",
                                 "⌫", "0", ".", "="]
    readonly property string ops: "÷×−+()%"

    function evaluate(e) {
        const s = e.replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-");
        // Only digits & operators are allowed; no other code can get in.
        if (s.trim() === "" || !/^[0-9+\-*/().% ]+$/.test(s)) return null;
        try {
            const v = Function('"use strict"; return (' + s + ');')();
            if (typeof v !== "number" || !isFinite(v)) return null;
            return Math.round(v * 1e10) / 1e10;
        } catch (err) {
            return null;
        }
    }

    function preview() {
        const r = evaluate(expr);
        result = (r === null || String(r) === expr) ? "" : "= " + r;
    }

    function press(k) {
        if (k === "C") { expr = ""; result = ""; return; }
        if (k === "⌫") { expr = expr.slice(0, -1); preview(); return; }
        if (k === "=") {
            const r = evaluate(expr);
            if (r !== null) { expr = String(r).replace("-", "−"); result = ""; }
            return;
        }
        expr += k;
        preview();
    }

    Keys.onPressed: e => {
        const map = { "*": "×", "/": "÷", "-": "−", "x": "×" };
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.text === "=") press("=");
        else if (e.key === Qt.Key_Backspace) press("⌫");
        else if (e.key === Qt.Key_Delete || e.text === "c") press("C");
        else if (e.text !== "" && "0123456789.+()%".includes(e.text)) press(e.text);
        else if (map[e.text]) press(map[e.text]);
        else { e.accepted = false; return; }
        e.accepted = true;
    }

    // Display
    Rectangle {
        width: root.width
        height: 72
        radius: 14
        color: Theme.surface

        Txt {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            text: root.result
            color: Theme.textDim
        }

        Txt {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 12
            width: parent.width - 24
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            text: root.expr || "0"
            font.pixelSize: 24
            font.bold: true
        }
    }

    // Buttons
    Grid {
        columns: 4
        spacing: 8

        Repeater {
            model: root.keys

            delegate: Rectangle {
                id: key
                required property string modelData
                readonly property bool isEq: modelData === "="
                readonly property bool isOp: root.ops.includes(modelData) || modelData === "C" || modelData === "⌫"

                width: (root.width - 24) / 4
                height: 42
                radius: 12
                color: isEq ? Theme.accent
                    : keyMouse.containsMouse ? Theme.surfaceHi : Theme.surface
                scale: keyMouse.pressed ? 0.94 : 1

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                Behavior on scale { NumberAnimation { duration: 80 } }

                Txt {
                    anchors.centerIn: parent
                    text: key.modelData
                    font.pixelSize: 16
                    font.bold: key.isEq
                    color: key.isEq ? "#ffffff" : key.isOp ? "#7aa2ff" : Theme.text
                }

                MouseArea {
                    id: keyMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.press(key.modelData)
                }
            }
        }
    }
}
