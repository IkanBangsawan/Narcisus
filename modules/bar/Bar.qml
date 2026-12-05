import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import qs.config
import qs.components
import qs.services
import qs.modules.island

// Narcisus main bar. Everything here comes from Prefs (Settings > Bar & Island).
//   style  : grouped | spread | island (one capsule) | classic (full bar)
//   shape  : floating | notch (center cut into the top edge)
//   ground : classic (solid) | glass
//   sides  : capsules | wallpaper (grouped and spread only)
// The clock is always in the center (it is the island anchor).
PanelWindow {
    id: bar

    required property ShellScreen modelData
    screen: modelData

    // true = island is loaded. false = its QML tree is destroyed (0 MB).
    property bool islandOpen: false

    // "bezel" is an old saved value.
    readonly property string style: Prefs.barStyle === "bezel" ? "classic" : Prefs.barStyle
    readonly property bool grouped: style === "grouped" || style === "island"
    readonly property bool notch: Prefs.islandShape === "notch"

    // Distance from the clock pill to the inner edge of a side zone.
    //   floating            -> a small gap
    //   island + notch      -> zones sit INSIDE the notch body: a bit more room
    //   other styles + notch-> zones sit OUTSIDE the notch: body padding + flare + gap,
    //                          so the flare never runs under a capsule
    readonly property real zoneGap: !notch ? Theme.zoneGap
        : style === "island" ? Theme.zoneGap + 8
        : Theme.notchPad + Theme.notchFlare + Theme.zoneGap

    // Zones draw their own capsule only when nothing else is behind them.
    readonly property color zoneColor: style === "island" ? "transparent"
        : style !== "classic" && Prefs.sides === "wallpaper" ? "transparent"
        : Theme.groundSurface

    anchors {
        top: true
        left: true
        right: true
    }
    // With a notch the window starts at the screen edge; the total height is the same.
    // Window geometry is in SCREEN pixels, so it goes through px().
    margins {
        top: bar.notch ? 0 : Theme.px(Theme.barMargin)
        left: Theme.px(Theme.barMargin)
        right: Theme.px(Theme.barMargin)
    }
    // Sum of the two rounded parts (not the rounded sum): it is exactly what the
    // scaled strip below occupies (strip.y = snap(barMargin), height = snap(barHeight)),
    // so no half pixel is left over at 0.75x ... 1.5x.
    implicitHeight: Theme.px(Theme.barHeight) + (bar.notch ? Theme.px(Theme.barMargin) : 0)
    color: "transparent"

    WlrLayershell.namespace: "narcisus-bar"
    WlrLayershell.layer: WlrLayer.Top

    // Modules: only the ones placed on the bar get instantiated.
    Component { id: cWorkspaces; Workspaces { output: bar.modelData.name; color: "transparent" } }
    Component { id: cTitle; WindowTitle { width: Math.min(implicitWidth, Theme.titleMaxWidth) } }
    Component { id: cMusic; MusicPill { maxWidth: Theme.musicMaxWidth; onOpenRequested: IslandState.openRequest(bar.modelData.name, "media") } }
    Component { id: cTray; Tray { window: bar } }
    Component { id: cNetwork; NetworkIndicator {} }
    Component { id: cVolume; Volume {} }
    Component { id: cBattery; Battery {} }

    readonly property var modules: ({
        workspaces: cWorkspaces, title: cTitle, music: cMusic, tray: cTray,
        network: cNetwork, volume: cVolume, battery: cBattery
    })

    component Zone: Pill {
        id: zone
        // Inline components can't see ids from outside, so these are passed in.
        property var ids: []
        property var modules: ({})

        visible: ids.length > 0
        spacing: 14
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
            model: zone.ids

            delegate: Loader {
                required property string modelData
                anchors.verticalCenter: parent.verticalCenter
                visible: modelData !== "tray" || SystemTray.items.values.length > 0
                sourceComponent: zone.modules[modelData] ?? null
            }
        }
    }

    // Everything inside is drawn in logical pixels and scaled as a whole (Theme.uiScale).
    Item {
    id: scaler
    width: bar.width / Theme.uiScale
    height: bar.height / Theme.uiScale
    scale: Theme.uiScale
    transformOrigin: Item.TopLeft

    Item {
        id: strip
        y: bar.notch ? Theme.snap(Theme.barMargin) : 0
        width: parent.width
        height: Theme.snap(Theme.barHeight)

        // One height for the three capsules (left, clock, right): the tallest of
        // them. They are all centred on the same line, so they stay level and
        // symmetric whatever a module puts inside.
        readonly property real capH: Math.max(
            center.implicitHeight,
            leftZone.visible ? leftZone.implicitHeight : 0,
            rightZone.visible ? rightZone.implicitHeight : 0)

        // Notch geometry (the BODY, without the inverted corners).
        //   island style -> the notch wraps every zone (one shape)
        //   other styles -> the notch wraps only the clock
        // Island.qml starts its morph from exactly this width, so the unfold
        // begins where the notch already is.
        readonly property real capL: (leftZone.visible ? leftZone.x : center.x) - 4
        readonly property real capR: (rightZone.visible ? rightZone.x + rightZone.width : center.x + center.width) + 4
        readonly property real notchL: Theme.snap(bar.style === "island" ? capL - 4 : center.x - Theme.notchPad)
        readonly property real notchR: Theme.snap(bar.style === "island" ? capR + 4 : center.x + center.width + Theme.notchPad)
        readonly property real notchH: Theme.snap(Theme.barMargin + Theme.barHeight - 4)
        // Content inside the notch sits on the notch's centre, not the strip's.
        readonly property real notchOffset: !bar.notch ? 0
            : bar.style === "classic" ? -Theme.barMargin / 2
            : (notchH / 2) - (y + height / 2)

        // Full-width background (classic)
        Rectangle {
            visible: bar.style === "classic"
            x: 0
            y: bar.notch ? -strip.y : 0
            width: parent.width
            height: bar.notch ? Theme.barMargin + Theme.barHeight : parent.height
            topLeftRadius: bar.notch ? 0 : Theme.radius
            topRightRadius: bar.notch ? 0 : Theme.radius
            bottomLeftRadius: Theme.radius
            bottomRightRadius: Theme.radius
            color: Theme.ground
            border.width: 1
            border.color: Theme.border
        }

        // One capsule around everything (island style, floating)
        Rectangle {
            id: islandCapsule
            visible: bar.style === "island" && !bar.notch
            x: strip.capL
            width: strip.capR - strip.capL
            height: parent.height
            radius: height / 2
            color: Theme.ground
            border.width: 1
            border.color: Theme.border
        }

        // Notch: hangs from the top edge with inverted top corners.
        // Same silhouette the island unfolds into (components/NotchShape.qml).
        NotchShape {
            id: notchShape
            visible: bar.notch && bar.style !== "classic"
            x: strip.notchL - flare
            y: -strip.y
            width: strip.notchR - strip.notchL + 2 * flare
            height: strip.notchH
        }

        Zone {
            id: leftZone
            ids: Prefs.barLeft
            modules: bar.modules
            color: bar.zoneColor
            height: strip.capH
            x: bar.grouped ? Theme.snap(center.x - width - bar.zoneGap) : Theme.snap(4)
            // Inside the notch/full bar: centre on that surface.
            anchors.verticalCenterOffset: bar.style === "island" || bar.style === "classic" ? strip.notchOffset : 0
        }

        // Center
        Clock {
            id: center
            // Whole-pixel x (centerIn can land on a half pixel once scaled).
            x: Theme.snap((parent.width - width) / 2)
            height: strip.capH
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: strip.notchOffset
            color: bar.notch ? "transparent" : Theme.groundSurface
            onClicked: bar.islandOpen = true
        }

        Zone {
            id: rightZone
            ids: Prefs.barRight
            modules: bar.modules
            color: bar.zoneColor
            height: strip.capH
            x: bar.grouped ? Theme.snap(center.x + center.width + bar.zoneGap) : Theme.snap(parent.width - width - 4)
            anchors.verticalCenterOffset: bar.style === "island" || bar.style === "classic" ? strip.notchOffset : 0
        }
    }
    }   // scaler

    Connections {
        target: IslandState
        function onOpenRequest(output, mode) {
            if (output !== bar.modelData.name) return;
            if (!bar.islandOpen) {
                IslandState.startMode = mode;
                bar.islandOpen = true;
            } else if (IslandState.mode === mode && !DashLayout.arranging) {
                // Same keybind again = close. Not while arranging: Settings > Edit
                // asks for the dashboard that may already be open.
                IslandState.closeRequested();
            } else {
                IslandState.mode = mode;
            }
        }
    }

    LazyLoader {
        active: bar.islandOpen

        Island {
            screen: bar.modelData
            startWidth: bar.notch ? strip.notchR - strip.notchL : center.width
            startHeight: bar.notch ? strip.notchH : Theme.barHeight - 8
            onClosed: bar.islandOpen = false
        }
    }
}
