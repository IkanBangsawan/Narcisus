import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.components
import qs.services

// Packages: Updates / Installed / Find. Nothing is installed or removed here:
// every action opens kitty, so pacman's questions and the password stay there.
// All lists live in this component and are freed when the island closes.
FocusScope {
    id: root

    width: 600
    height: 440
    focus: true

    readonly property var tabs: ["Updates", "Installed", "Find"]
    readonly property int tab: IslandState.pkgTab   // reopens on the last list

    property string helper: ""       // yay | paru | ""
    property var updates: []
    property var installed: []       // [{ name, version, explicit, aur }]
    property var found: []
    property string filterBy: "you"  // you | all | aur
    property string notice: ""
    property string findNotice: ""
    property string ranTerm: ""

    readonly property string term: search.text.trim().toLowerCase()

    readonly property var rows: {
        if (tab === 0) return updates.filter(p => p.name.includes(term));
        if (tab === 1) return installed.filter(p => {
            if (term !== "") return p.name.includes(term);
            return filterBy === "all" || (filterBy === "you" ? p.explicit : p.aur);
        });
        return term.length >= 2 && term === ranTerm ? found : [];
    }

    Component.onCompleted: {
        helperProc.running = true;
        listProc.running = true;
        check();
    }

    function check() {
        if (updateProc.running) return;
        notice = "Checking for updates…";
        updateProc.running = true;
    }

    // Package names go in as separate arguments, never into the script text.
    function terminal(args) {
        Quickshell.execDetached(["kitty", "-e", "sh", "-c",
            "\"$@\"; s=$?; echo; if [ $s -eq 0 ]; then echo Done; else echo \"Stopped with status $s\"; fi; "
            + "echo 'Press Enter to close'; read _", "sh"].concat(args));
        IslandState.closeRequested();
    }

    function install(p) {
        if (!p) return;
        if (helper !== "") terminal([helper, "-S", "--", p.name]);
        else if (p.repo !== "AUR") terminal(["sudo", "pacman", "-S", "--", p.name]);
        else findNotice = "AUR packages need yay or paru";
    }

    function remove(name) { terminal(["sudo", "pacman", "-Rns", "--", name]); }

    function updateAll() {
        terminal(helper !== "" ? [helper, "-Syu"] : ["sudo", "pacman", "-Syu"]);
    }

    Process {
        id: helperProc
        command: ["sh", "-c", "command -v yay >/dev/null && echo yay || { command -v paru >/dev/null && echo paru; }"]
        stdout: StdioCollector { onStreamFinished: root.helper = this.text.trim() }
    }

    Process {
        id: listProc
        command: ["sh", "-c", "pacman -Q; echo @@; pacman -Qqe; echo @@; pacman -Qqm"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [all, explicit, foreign] = this.text.split("@@\n");
                const e = new Set((explicit ?? "").split("\n"));
                const f = new Set((foreign ?? "").split("\n"));
                root.installed = all.split("\n").filter(l => l !== "").map(l => {
                    const [name, version] = l.split(" ");
                    return { name: name, version: version, explicit: e.has(name), aur: f.has(name) };
                });
            }
        }
    }

    Process {
        id: updateProc
        command: ["sh", "-c", "checkupdates 2>/dev/null; echo \"@@ $?\"; "
            + "h=$(command -v yay || command -v paru) && \"$h\" -Qua 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                let repo = "repo", status = "0";
                for (const line of this.text.split("\n")) {
                    if (line.startsWith("@@ ")) { status = line.slice(3); repo = "AUR"; continue; }
                    const m = line.match(/^(\S+) (\S+) -> (\S+)/);
                    if (m) list.push({ name: m[1], version: m[2] + " → " + m[3], repo: repo });
                }
                root.updates = list;
                // checkupdates: 0 = updates, 2 = none, anything else = failed.
                root.notice = status === "127" ? "Repo updates need pacman-contrib (checkupdates)"
                    : status !== "0" && status !== "2" ? "Could not check the repositories"
                    : list.length + " updates";
            }
        }
    }

    // Find: 250 ms after typing stops (one-shot).
    Timer {
        id: debounce
        interval: 250
        onTriggered: root.find()
    }

    function find() {
        if (tab !== 2 || term.length < 2 || findProc.running || term === ranTerm) return;
        ranTerm = term;
        found = [];
        findNotice = "Searching…";
        const q = encodeURIComponent(term);
        findProc.command = ["sh", "-c",
            "LANG=C pacman -Ss -- \"$1\"; echo @@AUR; r=$(curl -sf --max-time 8 \"$2\"); printf '%s\\n' \"$r\"; "
            + "echo @@SUG; case \"$r\" in *'Too many'*) curl -sf --max-time 8 \"$3\";; esac; "
            + "echo; echo @@QQ; pacman -Qq",
            "sh", term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"),
            "https://aur.archlinux.org/rpc/v5/search/" + q + "?by=name",
            "https://aur.archlinux.org/rpc/v5/suggest/" + q];
        findProc.running = true;
    }

    function parseFind(text) {
        const parts = text.split(/@@(?:AUR|SUG|QQ)\n/);
        const have = new Set((parts[3] ?? "").split("\n"));
        const out = [];

        for (const line of parts[0].split("\n")) {
            const m = line.match(/^([^\/\s]+)\/(\S+) (\S+)/);
            if (m && m[2].includes(ranTerm))
                out.push({ name: m[2], version: m[3], repo: m[1], extra: "", have: have.has(m[2]) });
        }

        let note = "";
        try {
            const j = JSON.parse(parts[1]);
            if (j.type === "error") {
                const names = JSON.parse(parts[2].trim() || "[]").slice(0, 20);
                for (const n of names)
                    out.push({ name: n, version: "", repo: "AUR", extra: "", have: have.has(n) });
                note = "Too many AUR matches: first 20 names starting with the term";
            } else {
                for (const r of j.results)
                    out.push({
                        name: r.Name, version: r.Version, repo: "AUR", have: have.has(r.Name),
                        extra: r.NumVotes + " votes" + (r.OutOfDate ? " · out of date" : "")
                    });
            }
        } catch (e) {
            note = "AUR unreachable: repository results only";
        }

        // Exact, then prefix, then contains; repositories before the AUR.
        const rank = p => (p.name === ranTerm ? 0 : p.name.startsWith(ranTerm) ? 2 : 4)
            + (p.repo === "AUR" ? 1 : 0);
        found = out.sort((a, b) => rank(a) - rank(b)).slice(0, 100);
        findNotice = note || found.length + " results";
    }

    Process {
        id: findProc
        stdout: StdioCollector { onStreamFinished: root.parseFind(this.text) }
        // The term changed while searching: search again.
        onExited: Qt.callLater(root.find)
    }

    onTermChanged: if (tab === 2) debounce.restart()
    onTabChanged: {
        list.currentIndex = 0;
        if (tab === 2) debounce.restart();
    }

    SearchField {
        id: search
        anchors.left: parent.left
        anchors.right: tabRow.left
        anchors.rightMargin: 8
        focus: true
        placeholder: root.tab === 2 ? "Find a package" : "Filter"

        onKeyPressed: e => {
            if (e.key === Qt.Key_Tab) IslandState.pkgTab = (root.tab + 1) % 3;
            else if (e.key === Qt.Key_Up) list.decrementCurrentIndex();
            else if (e.key === Qt.Key_Down) list.incrementCurrentIndex();
            else return;
            e.accepted = true;
        }
        // Enter only installs, and only in Find. It never removes.
        onAccepted: if (root.tab === 2) root.install(root.rows[list.currentIndex])
    }

    Row {
        id: tabRow
        anchors.right: parent.right
        anchors.verticalCenter: search.verticalCenter
        spacing: 4

        Repeater {
            model: root.tabs

            delegate: Button {
                required property string modelData
                required property int index
                text: modelData
                primary: root.tab === index
                onClicked: IslandState.pkgTab = index
            }
        }
    }

    ListView {
        id: list
        anchors.top: search.bottom
        anchors.topMargin: 10
        anchors.bottom: footer.top
        anchors.bottomMargin: 8
        width: parent.width
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows

        delegate: Rectangle {
            id: pkg
            required property var modelData
            required property int index
            readonly property bool lit: root.tab === 2 && ListView.isCurrentItem

            width: ListView.view.width
            height: 40
            radius: 10
            color: lit ? Theme.accentBg : hover.hovered ? Theme.surfaceHi : Theme.card

            HoverHandler { id: hover }

            MouseArea {
                anchors.fill: parent
                onClicked: list.currentIndex = pkg.index
                onDoubleClicked: if (root.tab === 2) root.install(pkg.modelData)
            }

            Column {
                x: 12
                width: parent.width - 120
                anchors.verticalCenter: parent.verticalCenter

                Txt {
                    width: parent.width
                    text: pkg.modelData.name
                    font.bold: true
                    elide: Text.ElideRight
                }
                Txt {
                    width: parent.width
                    text: [pkg.modelData.version,
                        pkg.modelData.repo ?? (pkg.modelData.aur ? "AUR" : ""),
                        pkg.modelData.extra ?? "",
                        root.tab === 2 && pkg.modelData.have ? "installed" : ""
                    ].filter(s => s).join(" · ")
                    font.pixelSize: 10
                    color: Theme.textDim
                    elide: Text.ElideRight
                }
            }

            Button {
                visible: root.tab === 1 && hover.hovered
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: "Remove"
                onClicked: root.remove(pkg.modelData.name)
            }
        }
    }

    Item {
        id: footer
        anchors.bottom: parent.bottom
        width: parent.width
        height: 30

        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: root.tab === 0 ? root.notice
                : root.tab === 1 ? root.rows.length + " packages"
                : root.term.length < 2 ? "Type at least 2 letters" : root.findNotice
            color: Theme.textDim
            font.pixelSize: 11
        }

        Row {
            anchors.right: parent.right
            spacing: 6

            Button {
                visible: root.tab === 0
                text: "Check"
                onClicked: root.check()
            }
            Button {
                visible: root.tab === 0
                text: "Update everything"
                primary: true
                onClicked: root.updateAll()
            }

            Repeater {
                model: root.tab === 1 ? [["you", "By you"], ["all", "All"], ["aur", "AUR"]] : []

                delegate: Button {
                    required property var modelData
                    text: modelData[1]
                    primary: root.filterBy === modelData[0]
                    onClicked: root.filterBy = modelData[0]
                }
            }
        }
    }
}
