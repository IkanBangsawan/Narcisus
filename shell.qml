//@ pragma UseQApplication
// UseQApplication is required for tray right-click menus.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.bar
import qs.modules.settings
import qs.modules.keys
import qs.modules.lock
import qs.modules.screenshot
import qs.modules.wallpaper

ShellRoot {
    id: root

    // Reads the active power profile once at startup, and creates SysState so
    // the "auto battery mode" listener exists. BatteryAlert listens to UPower
    // (low / full battery, charger plugged): signals only, no polling.
    Component.onCompleted: {
        SysState.refresh();
        BatteryAlert.init();
    }

    // Wallpaper on the background layer, one per monitor.
    Variants {
        model: Quickshell.screens
        delegate: Component {
            WallpaperWindow {}
        }
    }

    // qs -p ~/Narcisus ipc call wallpaper random
    // qs -p ~/Narcisus ipc call wallpaper set /absolute/path.jpg
    IpcHandler {
        target: "wallpaper"

        function random(): void { WallpaperState.random(); }
        function set(path: string): void { WallpaperState.set(path); }
    }

    // One bar per monitor (eDP-1, HDMI-A-1, ...).
    Variants {
        model: Quickshell.screens
        delegate: Component {
            Bar {}
        }
    }

    // Settings window: 0 MB of QML while closed.
    LazyLoader {
        active: Prefs.windowOpen

        SettingsWindow {}
    }

    // Settings: a transparent click-away window on every OTHER monitor, so a click
    // anywhere outside the card closes it. Same 0 MB rule: only while Settings is open.
    LazyLoader {
        active: Prefs.windowOpen

        Variants {
            model: Quickshell.screens
            delegate: Component {
                AwayWindow {}
            }
        }
    }

    LazyLoader {
        active: IslandState.keyWindowOpen

        KeyWindow {}
    }

    // Screenshot overlay (frozen frame + dock): 0 MB outside a screenshot session.
    LazyLoader {
        active: ShotState.active

        ShotOverlay {}
    }

    // Session lock: its QML tree only exists while locked.
    LazyLoader {
        active: LockState.active

        LockScreen {}
    }

    // qs -p ~/Narcisus ipc call lock lock   (there is deliberately no unlock)
    IpcHandler {
        target: "lock"

        function lock(): void { LockState.lock(); }
    }

    // Clipboard history feeder (wl-paste -> cliphist store). Only exists while
    // Settings > Launcher > Clipboard > "Keep a history" is on.
    LazyLoader {
        active: Prefs.clipboardWatch

        ClipWatcher {}
    }

    // Open the island on the focused monitor.
    function openIsland(mode: string): void {
        const ws = Niri.workspaces.find(w => w.is_focused);
        IslandState.openRequest(ws?.output ?? Quickshell.screens[0].name, mode);
    }

    // qs -p ~/Narcisus ipc call island dashboard
    IpcHandler {
        target: "island"

        function dashboard(): void { root.openIsland("dashboard"); }
    }

    // qs -p ~/Narcisus ipc call launcher toggle | clipboard | windows | desk
    // The island opens in its launcher face; the sigil variants start with the
    // field already in that mode. The same call again closes it.
    IpcHandler {
        target: "launcher"

        function toggle(): void { root.openIsland("launcher"); }
        function clipboard(): void { Launcher.query = Launcher.sigilOf("clipboard"); root.openIsland("launcher"); }
        function windows(): void { Launcher.query = Launcher.sigilOf("windows"); root.openIsland("launcher"); }
        function desk(): void { Launcher.query = Launcher.sigilOf("desk"); root.openIsland("launcher"); }
    }

    // qs -p ~/Narcisus ipc call media toggle
    // Music player + 10-band equalizer, as an island face. The same call again closes it.
    IpcHandler {
        target: "media"

        function toggle(): void { root.openIsland("media"); }
    }

    // qs -p ~/Narcisus ipc call keys sheet | window
    IpcHandler {
        target: "keys"

        function sheet(): void { root.openIsland("keys"); }
        function window(): void { IslandState.keyWindowOpen = !IslandState.keyWindowOpen; }
    }

    // qs -p ~/Narcisus ipc call packages toggle
    IpcHandler {
        target: "packages"

        function toggle(): void { root.openIsland("packages"); }
    }

    // qs -p ~/Narcisus ipc call camera toggle
    // Opens the island on its Camera page; the same call again closes it.
    IpcHandler {
        target: "camera"

        function toggle(): void {
            IslandState.page = IslandState.pageIndex("Camera.qml");
            root.openIsland("app");
        }
    }

    // qs -p ~/Narcisus ipc call screenshot open | region | window | fullscreen
    // All open the same unified overlay (frozen frame + dock), just with another
    // starting selection. The same call again while it is up cancels it.
    // An open island (Camera, dashboard, an error...) is NOT closed: it is in the picture.
    IpcHandler {
        target: "screenshot"

        function open(): void { ShotState.begin("region"); }
        function region(): void { ShotState.begin("region"); }
        function window(): void { ShotState.begin("window"); }
        function fullscreen(): void { ShotState.begin("fullscreen"); }
    }

    // qs -p ~/Narcisus ipc call settings toggle
    IpcHandler {
        target: "settings"

        function toggle(): void {
            Prefs.windowOpen = !Prefs.windowOpen;
        }
    }

    // qs -p ~/Narcisus ipc call idle toggle | on | off
    // Keep awake (services/IdleState.qml). Not saved: off again after a restart.
    IpcHandler {
        target: "idle"

        function toggle(): void { IdleState.toggleKeepAwake(); }
        function on(): void { IdleState.setKeepAwake(true); }
        function off(): void { IdleState.setKeepAwake(false); }
    }
}
