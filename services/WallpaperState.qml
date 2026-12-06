pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which wallpaper is on screen. The picture itself is drawn by
// modules/wallpaper/WallpaperWindow.qml (no external daemon); the path is saved
// as "wallpaperPath" in settings.json. Colours follow through ShellPalette
// (ImageMagick). One-shot processes only, nothing runs in the background.
Singleton {
    id: root

    readonly property string path: Prefs.wallpaperPath
    readonly property string bundled: Quickshell.shellPath("assets/wallpapers/default.jpg")
    readonly property string home: Quickshell.env("HOME")

    // $NARCISUS_WALLS, else ~/.config/walls; ~/Pictures/Wallpapers if that is missing.
    readonly property string dir: Quickshell.env("NARCISUS_WALLS") || home + "/.config/walls"
    readonly property string fallbackDir: home + "/Pictures/Wallpapers"

    function set(image: string): void {
        if (!image.startsWith("/")) {
            console.warn("wallpaper: need an absolute path, got", image);
            return;
        }
        Prefs.wallpaperPath = image;
        ShellPalette.generate(image);
    }

    // A random picture other than the current one.
    function random(): void {
        if (!pick.running) pick.running = true;
    }

    Process {
        id: pick
        command: ["sh", "-c",
            "d=\"$1\"; [ -d \"$d\" ] || d=\"$2\"; "
            + "find -L \"$d\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) "
            + "| grep -Fxv -- \"$3\" | shuf -n1",
            "sh", root.dir, root.fallbackDir, root.path]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.replace(/\n+$/, "");
                if (p !== "") root.set(p);
            }
        }
    }

    // Startup: keep the saved picture if it still exists, else the one the old
    // wallpaper.sh remembered, else the default.
    Process {
        id: restore
        command: ["sh", "-c",
            "for p in \"$1\" \"$(cat \"$2\" 2>/dev/null)\" \"$3\" \"$4\"; do "
            + "[ -f \"$p\" ] && { printf '%s' \"$p\"; break; }; done",
            "sh", Prefs.wallpaperPath, root.home + "/.config/narcisus/wallpaper",
            root.fallbackDir + "/default.jpg", root.bundled]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text !== "" && this.text !== Prefs.wallpaperPath) root.set(this.text);
            }
        }
    }

    Component.onCompleted: restore.running = true
}
