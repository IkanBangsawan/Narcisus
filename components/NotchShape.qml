import QtQuick
import QtQuick.Shapes
import qs.config

// The notch silhouette: a body hanging from the top edge of the screen, with
// the two top corners INVERTED (concave "shoulders") so it melts into the
// bezel instead of looking like a box glued to the edge.
//
//      ╲________________╱   <- flare (inverted corners), flush with y = 0
//       │              │
//       ╰──────────────╯    <- bottomRadius
//
// One file, drawn by two places: the bar (notch at rest) and the island
// (notch unfolded). If they drew different shapes the morph would jump.
// (Pattern from k4/core/SiluetaIsla.qml and pocket-dots TopShell notch.)
//
// Geometry: the item is (body + 2*flare) wide. The body starts at x = flare.
// Callers place it with x = bodyX - flare and width = bodyW + 2*flare.
//
// Radii are clamped by height AND width: with too little room the curves of
// both ends cross and the path turns into a rectangle or a "mushroom".
Shape {
    id: root

    property real flare: Theme.notchFlare
    property real bottomRadius: Theme.notchRadius
    property color fill: Theme.ground

    preferredRendererType: Shape.CurveRenderer
    antialiasing: true

    ShapePath {
        id: p

        fillColor: root.fill
        strokeWidth: 0
        strokeColor: "transparent"

        // circle approximation constant for cubic béziers
        readonly property real k: 0.5523
        readonly property real ik: 1 - k

        readonly property real h: root.height
        readonly property real fl: Math.max(0, Math.min(root.flare, h / 2, root.width / 6))
        readonly property real w: Math.max(0, root.width - 2 * fl)   // body width
        readonly property real rb: Math.max(0, Math.min(root.bottomRadius, h - fl, w / 2))

        startX: 0; startY: 0

        // inverted top-left corner
        PathCubic {
            control1X: p.fl * p.k; control1Y: 0
            control2X: p.fl;       control2Y: p.fl * p.ik
            x: p.fl;               y: p.fl
        }
        PathLine { x: p.fl; y: p.h - p.rb }
        // bottom-left
        PathCubic {
            control1X: p.fl;                control1Y: p.h - p.rb * p.ik
            control2X: p.fl + p.rb * p.ik;  control2Y: p.h
            x: p.fl + p.rb;                 y: p.h
        }
        PathLine { x: p.fl + p.w - p.rb; y: p.h }
        // bottom-right
        PathCubic {
            control1X: p.fl + p.w - p.rb * p.ik; control1Y: p.h
            control2X: p.fl + p.w;               control2Y: p.h - p.rb * p.ik
            x: p.fl + p.w;                       y: p.h - p.rb
        }
        PathLine { x: p.fl + p.w; y: p.fl }
        // inverted top-right corner
        PathCubic {
            control1X: p.fl + p.w;              control1Y: p.fl * p.ik
            control2X: p.fl + p.w + p.fl * p.k; control2Y: 0
            x: p.fl + p.w + p.fl;               y: 0
        }
        PathLine { x: 0; y: 0 }
    }
}
