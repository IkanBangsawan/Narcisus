pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Face unlock (howdy): what is installed, plus the enrolment helpers used by
// Settings > Camera & Face. It holds no timers and no camera: the scan itself
// is a second PamContext inside modules/lock/LockContext.qml.
//
// The scan uses its OWN PAM service (/etc/pam.d/narcisus-face, face only), not
// /etc/pam.d/login. That is what lets the password and the face run side by
// side: the password conversation never waits on howdy, and /etc/pam.d/login,
// sudo and the greeter stay untouched.
Singleton {
    id: root

    readonly property string pamService: "narcisus-face"
    readonly property string pamFile: "/etc/pam.d/" + pamService

    // Filled by check().
    property bool checked: false
    property bool installed: false       // the `howdy` command exists
    property string modulePath: ""       // pam_python.so (howdy 2.x) or pam_howdy.so (howdy 3 beta)
    property bool serviceReady: false    // /etc/pam.d/narcisus-face is readable
    // Only used for messages, never to reject the module: can this user read pam.py?
    property bool scriptReadable: false

    readonly property bool usable: installed && modulePath !== "" && serviceReady

    readonly property bool usesPython: modulePath.indexOf("pam_python") >= 0

    // howdy 2.x runs pam.py through pam_python; howdy 3.x ships a native module.
    readonly property string pamLine: usesPython
        ? "auth sufficient " + modulePath.split("/").pop() + " /lib/security/howdy/pam.py"
        : "auth sufficient " + modulePath.split("/").pop()

    // First missing requirement, "" when usable.
    readonly property string problem: !installed ? "howdy is not installed"
        : modulePath === "" ? "howdy PAM module not found"
        : !serviceReady ? pamFile + " is missing" : ""

    signal checkDone()

    // One quick `sh`, run when the lock screen appears and when Settings opens.
    function check() {
        if (!probe.running) probe.running = true;
    }

    // pam_python wins, unless pam.py is verifiably absent (searchable directory,
    // no file) and a native module exists. A permission-denied directory does
    // not count as absent.
    Process {
        id: probe
        command: ["sh", "-c",
            "command -v howdy >/dev/null 2>&1 && echo HOWDY; "
            + "py=; native=; "
            + "for f in /usr/lib/security/pam_python.so /lib/security/pam_python.so "
            + "/usr/lib/security/pam_python3.so; do [ -e \"$f\" ] && { py=$f; break; }; done; "
            + "for f in /usr/lib/security/pam_howdy.so /lib/security/pam_howdy.so; do "
            + "[ -e \"$f\" ] && { native=$f; break; }; done; "
            + "d=/lib/security/howdy; "
            + "[ -n \"$native\" ] && [ -x $d ] && [ ! -e $d/pam.py ] && py=; "
            + "echo \"MODULE=${py:-$native}\"; "
            + "[ -r $d/pam.py ] && echo SCRIPT; "
            + "[ -r " + root.pamFile + " ] && echo SERVICE; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text;
                root.installed = t.includes("HOWDY");
                const m = t.match(/MODULE=(\S+)/);
                root.modulePath = m ? m[1] : "";
                root.serviceReady = t.includes("SERVICE");
                root.scriptReadable = t.includes("SCRIPT");
                root.checked = true;
                root.checkDone();
            }
        }
    }

    // ── helpers that need a root shell: run them in a terminal ──
    // `--hold` keeps the window open so the output can be read.
    Process {
        id: task
        onExited: root.check()
    }

    function terminal(args) {
        if (task.running) return;
        task.command = ["kitty", "--hold", "-e"].concat(args);
        task.running = true;
    }

    function enroll() { terminal(["sudo", "howdy", "add"]); }
    function listModels() { terminal(["sudo", "howdy", "list"]); }

    // Writes /etc/pam.d/narcisus-face (face only; a failed scan falls through
    // to pam_deny, and the password is handled by the normal "login" service).
    function createService() {
        if (modulePath === "") return;
        terminal(["sh", "-c",
            "printf '%s\\n' '#%PAM-1.0' '" + pamLine + "' 'auth required pam_deny.so' "
            + "'account required pam_permit.so' | sudo tee " + pamFile + " && echo && echo 'Created " + pamFile + "'"]);
    }
}
