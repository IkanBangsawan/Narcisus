import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Native session lock (ext-session-lock-v1). niri shows one surface per monitor
// and nothing else until `locked` is set back to false.
// Never destroy this object while it is still locked.
Scope {
    id: root

    LockContext {
        id: ctx
        onAuthenticated: unlockTimer.start()   // lets the fade-out play
    }

    WlSessionLock {
        id: sessionLock
        locked: true

        surface: Component {
            LockSurface { context: ctx }
        }
    }

    Timer {
        id: unlockTimer
        interval: 180
        onTriggered: {
            sessionLock.locked = false;
            releaseTimer.start();
        }
    }

    Timer {
        id: releaseTimer
        interval: 100
        onTriggered: LockState.release()
    }

    // The compositor refused the lock (e.g. hyprlock already holds it): drop
    // our state so the next lock request works. Read once, not bound, because
    // WlSessionLock does not reliably signal changes of `locked`.
    Timer {
        interval: 3000
        running: true
        onTriggered: {
            if (!sessionLock.locked && !sessionLock.secure) {
                console.warn("lock: the compositor did not grant the session lock");
                LockState.release();
            }
        }
    }
}
