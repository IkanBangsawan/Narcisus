import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.components
import qs.services

// Tetris (Impasto "Games" style: blue blocks on black).
// ← → move, ↑ / X rotate, ↓ soft drop, Space hard drop, P pause, Enter start.
// The game timer only runs while playing; closing the island ends the game.
// The best score is saved to ~/.config/narcisus/games.json.
Item {
    id: root

    width: 268
    height: boardBg.height
    focus: true

    readonly property int cols: 10
    readonly property int rows: 20
    readonly property int cell: 12
    readonly property var colors: ["#2f6bf0", "#4f8cff", "#36b3e0", "#3ecf6e", "#7aa2ff", "#5b6cff", "#2a9d8f"]
    // n = rotation box size
    readonly property var shapes: [
        { n: 4, c: [[0, 1], [1, 1], [2, 1], [3, 1]] },   // I
        { n: 2, c: [[0, 0], [1, 0], [0, 1], [1, 1]] },   // O
        { n: 3, c: [[1, 0], [0, 1], [1, 1], [2, 1]] },   // T
        { n: 3, c: [[1, 0], [2, 0], [0, 1], [1, 1]] },   // S
        { n: 3, c: [[0, 0], [1, 0], [1, 1], [2, 1]] },   // Z
        { n: 3, c: [[0, 0], [0, 1], [1, 1], [2, 1]] },   // J
        { n: 3, c: [[2, 0], [0, 1], [1, 1], [2, 1]] }    // L
    ]

    property var board: new Array(200).fill(0)
    property var piece: null
    property int nextT: rand()
    property int score: 0
    property int lines: 0
    readonly property int level: 1 + Math.floor(lines / 10)
    property bool running: false
    property bool paused: false
    property bool over: false

    FileView {
        id: store
        path: IslandState.dataDir + "/games.json"
        blockLoading: true
        watchChanges: false

        JsonAdapter {
            id: saved
            property int tetrisBest: 0
        }
    }

    function rand() {
        return Math.floor(Math.random() * 7);
    }

    function cellsOf(p) {
        const s = shapes[p.t];
        let pts = s.c;
        for (let i = 0; i < ((p.r % 4) + 4) % 4; i++)
            pts = pts.map(([x, y]) => [s.n - 1 - y, x]);
        return pts.map(([x, y]) => [x + p.x, y + p.y]);
    }

    function collides(p) {
        for (const [x, y] of cellsOf(p)) {
            if (x < 0 || x >= cols || y >= rows) return true;
            if (y >= 0 && board[y * cols + x]) return true;
        }
        return false;
    }

    function start() {
        board = new Array(200).fill(0);
        score = 0;
        lines = 0;
        over = false;
        paused = false;
        running = true;
        nextT = rand();
        spawn();
        root.forceActiveFocus();
    }

    function spawn() {
        const p = { t: nextT, r: 0, x: 3, y: 0 };
        nextT = rand();
        if (collides(p)) { gameOver(); return; }
        piece = p;
    }

    function gameOver() {
        running = false;
        over = true;
        piece = null;
        if (score > saved.tetrisBest) {
            saved.tetrisBest = score;
            store.writeAdapter();
        }
    }

    function tryMove(dx, dy, dr) {
        if (!piece || !running || paused) return false;
        const p = { t: piece.t, r: piece.r + dr, x: piece.x + dx, y: piece.y + dy };
        if (collides(p)) return false;
        piece = p;
        return true;
    }

    function rotate() {
        // Simple wall kick: try shifting sideways if it hits a wall.
        for (const k of [0, -1, 1, -2, 2])
            if (tryMove(k, 0, 1)) return;
    }

    function step() {
        if (!tryMove(0, 1, 0)) lock();
    }

    function softDrop() {
        if (tryMove(0, 1, 0)) score += 1;
        else lock();
    }

    function hardDrop() {
        if (!piece || !running || paused) return;
        let d = 0;
        while (tryMove(0, 1, 0)) d++;
        score += d * 2;
        lock();
    }

    function lock() {
        if (!piece) return;
        const b = board.slice();
        for (const [x, y] of cellsOf(piece)) {
            if (y < 0) { gameOver(); return; }
            b[y * cols + x] = piece.t + 1;
        }
        const kept = [];
        let cleared = 0;
        for (let y = 0; y < rows; y++) {
            const row = b.slice(y * cols, (y + 1) * cols);
            if (row.every(v => v)) cleared++;
            else kept.push(row);
        }
        while (kept.length < rows) kept.unshift(new Array(cols).fill(0));
        board = [].concat(...kept);
        if (cleared) {
            score += [0, 100, 300, 500, 800][cleared] * level;
            lines += cleared;
        }
        piece = null;
        spawn();
    }

    // Ghost = where the piece will land.
    readonly property var ghost: {
        if (!piece) return null;
        const p = Object.assign({}, piece);
        while (!collides(Object.assign({}, p, { y: p.y + 1 }))) p.y++;
        return p;
    }

    // What gets drawn: board + ghost (-1) + active piece.
    readonly property var view: {
        const v = board.slice();
        if (ghost)
            for (const [x, y] of cellsOf(ghost)) if (y >= 0) v[y * cols + x] = -1;
        if (piece)
            for (const [x, y] of cellsOf(piece)) if (y >= 0) v[y * cols + x] = piece.t + 1;
        return v;
    }

    readonly property var nextCells: {
        const c = shapes[nextT].c;
        const minY = Math.min(...c.map(p => p[1]));
        return c.map(([x, y]) => x + "," + (y - minY));
    }

    Timer {
        interval: Math.max(90, 650 - (root.level - 1) * 55)
        repeat: true
        running: root.running && !root.paused
        onTriggered: root.step()
    }

    Keys.onPressed: e => {
        switch (e.key) {
        case Qt.Key_Left: root.tryMove(-1, 0, 0); break;
        case Qt.Key_Right: root.tryMove(1, 0, 0); break;
        case Qt.Key_Down: if (root.running && !root.paused) root.softDrop(); break;
        case Qt.Key_Up:
        case Qt.Key_X: root.rotate(); break;
        case Qt.Key_Space: root.hardDrop(); break;
        case Qt.Key_P: if (root.running) root.paused = !root.paused; break;
        case Qt.Key_Return:
        case Qt.Key_Enter: if (!root.running) root.start(); break;
        default: e.accepted = false; return;
        }
        e.accepted = true;
    }

    // Board
    Rectangle {
        id: boardBg
        width: root.cols * root.cell + 3
        height: root.rows * root.cell + 3
        radius: 8
        color: "#07070a"
        border.width: 1
        border.color: Theme.border

        Grid {
            x: 2
            y: 2
            columns: root.cols
            spacing: 1

            Repeater {
                model: 200

                delegate: Rectangle {
                    required property int index
                    readonly property int v: root.view[index]

                    width: root.cell - 1
                    height: root.cell - 1
                    radius: 2
                    color: v > 0 ? root.colors[v - 1]
                        : v < 0 ? "#1a2848" : "#0e0e12"
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "#cc07070a"
            visible: !root.running || root.paused

            Column {
                anchors.centerIn: parent
                spacing: 4

                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.paused ? "Paused" : root.over ? "Game over" : "Tetris"
                    font.pixelSize: 15
                    font.bold: true
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.paused ? "P to resume" : "Enter to play"
                    font.pixelSize: 10
                    color: Theme.textDim
                }
            }
        }
    }

    // Side panel
    Column {
        anchors.left: boardBg.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        spacing: 12

        Txt {
            text: "Next"
            font.pixelSize: 10
            color: Theme.textDim
        }

        Grid {
            columns: 4
            spacing: 2

            Repeater {
                model: 8

                delegate: Rectangle {
                    required property int index
                    width: 10
                    height: 10
                    radius: 2
                    color: root.nextCells.includes((index % 4) + "," + Math.floor(index / 4))
                        ? root.colors[root.nextT] : "transparent"
                }
            }
        }

        Stat { label: "Score"; value: root.score }
        Stat { label: "Lines"; value: root.lines }
        Stat { label: "Level"; value: root.level }
        Stat { label: "Best"; value: Math.max(saved.tetrisBest, root.score) }

        Button {
            primary: !root.running
            text: !root.running ? "Play" : root.paused ? "Resume" : "Pause"
            onClicked: {
                if (!root.running) root.start();
                else root.paused = !root.paused;
                root.forceActiveFocus();
            }
        }
    }

    component Stat: Column {
        property string label
        property int value
        spacing: 1

        Txt {
            text: parent.label
            font.pixelSize: 10
            color: Theme.textDim
        }
        Txt {
            text: parent.value
            font.pixelSize: 14
            font.bold: true
        }
    }
}
