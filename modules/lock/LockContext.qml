import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import qs.services

// State shared by every monitor's surface: password buffer, PAM, wallpapers and
// system figures. It only exists while locked.
Scope {
    id: root

    property string buffer: ""
    property string status: "idle"      // idle | checking | error
    property string message: ""
    property bool unlocking: false
    signal authenticated()
    signal failed()

    // Face unlock (howdy). A SECOND PamContext (facePam) runs beside the password one,
    // so typing is never blocked while the camera looks for you.
    //   off      : disabled in Settings, or not detected yet
    //   idle     : ready, not scanning (click the icon or press Enter on an empty field)
    //   scanning : howdy has the webcam
    //   failed   : missing setup / no match / timeout / error (webcam released)
    //   ok       : matched, unlocking
    property string faceState: "off"
    property string faceError: ""       // why the last scan failed, shown by LockFace
    property bool _autoScanned: false   // one automatic scan per lock

    property var wallpapers: ({})       // output name -> image path

    property real cpu: 0                // 0..1
    property real ram: 0
    property real disk: 0
    property real temp: 0               // °C
    property var _lastCpu: null

    onBufferChanged: {
        if (buffer === "") return;
        faceError = "";
        if (status === "error") { status = "idle"; message = ""; }
    }

    function submit() {
        if (unlocking || status === "checking" || buffer === "") return;
        // A password is on its way: let go of the webcam.
        stopFace();
        faceError = "";
        status = "checking";
        message = "";
        if (!pam.start()) fail("Cannot start PAM");
    }

    function fail(text) {
        buffer = "";
        status = "error";
        message = text;
        failed();
    }

    // "login" is the default PAM service (/etc/pam.d/login), current user.
    PamContext {
        id: pam
        property string note: ""

        onActiveChanged: if (active) note = ""
        onPamMessage: {
            if (responseRequired) respond(root.buffer);
            else if (message !== "") note = message;   // e.g. faillock notice
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.stopFace();
                root.buffer = "";
                root.unlocking = true;
                root.status = "idle";
                root.authenticated();
            } else if (!root.unlocking) {   // not after a face unlock aborted this conversation
                root.fail(note !== "" ? note
                    : result === PamResult.MaxTries ? "Too many attempts" : "Wrong password");
            }
        }
    }

    Component.onCompleted: {
        if (Prefs.faceUnlock) {
            // Known good from an earlier check: light the camera now, then re-verify.
            if (FaceUnlock.checked && FaceUnlock.usable) autoScan();
            FaceUnlock.check();
        }
        Weather.refresh();
        Notifs.refresh();
        wallProc.running = true;
        statsProc.running = true;
    }

    // ── face unlock ──
    // Its own PAM service (/etc/pam.d/narcisus-face: only howdy, then pam_deny), so
    // this never waits behind the password prompt of "login" and never touches it.
    // howdy opens the webcam itself and closes it when the conversation ends;
    // every path below ends that conversation (success, failure, timeout, abort).
    PamContext {
        id: facePam
        config: FaceUnlock.pamService
        property string note: ""    // last text from howdy

        onPamMessage: {
            // A face-only service never asks for input. If a misconfigured one does,
            // give up instead of hanging with the camera on.
            if (responseRequired) {
                root.stopFace(true);
                root.faceError = "Face PAM file asked for input, rewrite it in Settings";
            } else if (message !== "") {
                note = message;
            }
        }
        onCompleted: result => {
            faceTimeout.stop();
            // Ignore the end of a scan we already abandoned (password typed, timeout).
            if (root.faceState !== "scanning" || root.unlocking) return;
            if (result === PamResult.Success) {
                root.faceState = "ok";
                root.faceError = "";
                root.buffer = "";
                root.message = "";
                root.unlocking = true;
                root.status = "idle";
                if (pam.active) pam.abort();   // the password conversation, if one is open
                root.authenticated();
            } else {
                root.faceState = "failed";
                root.faceError = !FaceUnlock.scriptReadable && FaceUnlock.usesPython
                    ? "Cannot read howdy's pam.py (check permissions)"
                    : note !== "" ? note : "Face not recognised"
            }
        }
        onError: error => {
            if (root.faceState !== "scanning") return;
            faceTimeout.stop();
            root.faceState = "failed";
            root.faceError = "Face unlock error: " + PamError.toString(error);
        }
    }

    function scanFace() {
        if (!Prefs.faceUnlock || unlocking || status === "checking" || faceState === "scanning") return;
        if (!FaceUnlock.usable) {   // clicked after a failed detection: look again
            FaceUnlock.check();
            return;
        }
        faceError = "";
        facePam.note = "";
        faceState = "scanning";
        faceTimeout.restart();
        if (!facePam.start()) {
            faceTimeout.stop();
            faceState = "failed";
            if (faceError === "") faceError = "Cannot start face unlock (" + FaceUnlock.pamFile + ")";
        }
    }

    function autoScan() {
        if (_autoScanned || status === "checking") return;
        _autoScanned = true;
        scanFace();
    }

    // Ends a scan and releases the webcam. `failed` only picks the icon afterwards.
    function stopFace(failed) {
        faceTimeout.stop();
        if (faceState === "scanning") faceState = failed ? "failed" : "idle";
        if (facePam.active) {
            facePam.abort();
            // howdy 2.x runs compare.py as a child of the PAM helper; aborting the
            // helper can orphan it with the camera still open.
            Quickshell.execDetached(["pkill", "-f", "howdy/compare\\.py"]);
        }
    }

    Component.onDestruction: stopFace()

    // howdy has its own timeout (4 s by default); this is only the safety net.
    Timer {
        id: faceTimeout
        interval: 12000
        onTriggered: {
            root.stopFace(true);
            root.faceError = "Face scan timed out";
        }
    }

    // Detection finished: start the first scan right away (no extra click).
    Connections {
        target: FaceUnlock
        function onCheckDone() {
            if (root.unlocking) return;
            if (!Prefs.faceUnlock) {
                root.stopFace();
                root.faceState = "off";
            } else if (FaceUnlock.usable) {
                if (root.faceState === "off") root.faceState = "idle";
                root.autoScan();
            } else {
                root.stopFace(true);
                root.faceState = "failed";
                root.faceError = FaceUnlock.problem;
            }
        }
    }

    Process {
        id: wallProc
        command: ["awww", "query"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of this.text.split("\n")) {
                    const m = line.match(/([A-Za-z][A-Za-z-]*-\d+): \d+x\d+.*image: (.+)$/);
                    if (m) map[m[1]] = m[2].trim();
                }
                root.wallpapers = map;
            }
        }
    }

    // The only timer that repeats, and it dies with the lock screen.
    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: statsProc.running = true
    }

    Process {
        id: statsProc
        command: ["sh", "-c",
            "head -n1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; "
            + "echo \"TEMP $(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -n1)\"; "
            + "echo \"DISK $(df -P / | awk 'NR==2{print $5}')\""]
        stdout: StdioCollector {
            onStreamFinished: root.parseStats(this.text)
        }
    }

    function parseStats(text) {
        let total = 0, avail = 0;
        for (const line of text.split("\n")) {
            const p = line.trim().split(/\s+/);
            if (p[0] === "cpu") {
                const v = p.slice(1, 9).map(Number);
                const all = v.reduce((a, b) => a + b, 0);
                const idle = v[3] + v[4];
                if (_lastCpu && all > _lastCpu.all)
                    cpu = 1 - (idle - _lastCpu.idle) / (all - _lastCpu.all);
                _lastCpu = { all: all, idle: idle };
            }
            else if (p[0] === "MemTotal:") total = Number(p[1]);
            else if (p[0] === "MemAvailable:") avail = Number(p[1]);
            else if (p[0] === "TEMP") temp = Number(p[1] || 0) / 1000;
            else if (p[0] === "DISK") disk = parseInt(p[1] || "0") / 100;
        }
        if (total > 0) ram = 1 - avail / total;
    }
}
