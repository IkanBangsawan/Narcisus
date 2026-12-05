import QtQuick
import qs.config
import qs.components
import qs.services

// Camera (island page) and Face unlock (lock screen).
// Face unlock needs howdy; the toggle only appears when `howdy` is found.
Column {
    id: root

    spacing: Theme.sectionGap

    // Detection runs once, when this page opens.
    Component.onCompleted: FaceUnlock.check()

    // Title + hint on the left, a switch on the right.
    component Setting: Rectangle {
        id: s

        property string title
        property string info
        property bool checked: false
        property bool locked: false
        signal toggled(bool value)

        width: parent.width
        height: Theme.rowHeight
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        Column {
            x: 16
            width: parent.width - 90
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Txt { text: s.title; font.bold: true }
            Txt {
                width: parent.width
                text: s.info
                color: Theme.textDim
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }

        ToggleSwitch {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            checked: s.checked
            enabled: !s.locked
            onToggled: v => s.toggled(v)
        }
    }

    // One line of the checklist: ✓ / ✗ + text.
    component Check: Row {
        id: c

        property bool ok: false
        property string label

        spacing: 8

        Txt { text: c.ok ? "\uf00c" : "\uf00d"; color: c.ok ? Theme.good : Theme.bad }
        Txt { text: c.label; color: Theme.textDim; font.pixelSize: 11 }
    }

    // ── Face unlock ──
    SectionTitle { text: "Face unlock" }

    Txt {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.pixelSize: 11
        text: "On the lock screen howdy looks for your face as soon as it appears, "
            + "while the password field keeps working. A failed scan never locks you out."
    }

    Setting {
        visible: FaceUnlock.installed
        title: "Unlock with my face"
        info: FaceUnlock.usable ? "Starts a scan when the screen locks, webcam off right after"
            : "Finish the steps below first"
        checked: Prefs.faceUnlock
        locked: !FaceUnlock.usable
        onToggled: v => Prefs.faceUnlock = v
    }

    Column {
        spacing: 5

        Check { ok: FaceUnlock.installed; label: FaceUnlock.installed ? "howdy found" : "howdy not found (yay -S howdy)" }
        Check {
            ok: FaceUnlock.modulePath !== ""
            label: FaceUnlock.modulePath !== "" ? "PAM module: " + FaceUnlock.modulePath : "PAM module (pam_python.so or pam_howdy.so) not found"
        }
        Check {
            ok: FaceUnlock.serviceReady
            label: FaceUnlock.serviceReady ? FaceUnlock.pamFile + " exists" : FaceUnlock.pamFile + " is missing"
        }
        Check {
            visible: FaceUnlock.installed && FaceUnlock.usesPython
            ok: FaceUnlock.scriptReadable
            label: FaceUnlock.scriptReadable ? "pam.py is readable"
                : "/lib/security/howdy/pam.py is not readable by your user, scans will fail"
        }
    }

    Flow {
        visible: FaceUnlock.installed
        width: parent.width
        spacing: 8

        Button {
            icon: "\uf067"
            text: "Add my face"
            primary: true
            onClicked: FaceUnlock.enroll()
        }
        Button {
            icon: "\uf0ca"
            text: "List saved faces"
            onClicked: FaceUnlock.listModels()
        }
        Button {
            visible: FaceUnlock.modulePath !== ""
            icon: "\uf013"
            text: FaceUnlock.serviceReady ? "Rewrite PAM file" : "Create PAM file"
            onClicked: FaceUnlock.createService()
        }
        Button {
            icon: "\uf021"
            text: "Re-check"
            onClicked: FaceUnlock.check()
        }
    }

    Txt {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.warn
        font.pixelSize: 10
        text: "Face recognition is weaker than a password, especially with a plain RGB webcam (a photo can fool it). "
            + "An infrared camera is much safer. The password always still works."
    }

    // ── Camera ──
    SectionTitle { text: "Camera"; topPadding: 8 }

    Setting {
        title: "Mirror preview"
        info: "Like a video call. Saved photos are not mirrored"
        checked: Prefs.cameraMirror
        onToggled: v => Prefs.cameraMirror = v
    }
    Setting {
        title: "Flip upside-down"
        info: "For a camera mounted the other way up"
        checked: Prefs.cameraFlip
        onToggled: v => Prefs.cameraFlip = v
    }

    Txt {
        color: Theme.textDim
        font.pixelSize: 11
        text: "Photos go to ~/Pictures/Camera. Open the camera from the dashboard, or: qs -p ~/Narcisus ipc call camera toggle"
        width: parent.width
        wrapMode: Text.WordWrap
    }
}
