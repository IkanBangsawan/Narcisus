pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.config

// The masked password: one mark per typed character. Used by the lock screen
// and by the preview in Settings > Lock Screen.
// It only gets a COUNT, never the text, so a shape can't hint at what was typed.
// Sizes are logical pixels: the parent window already applies Theme.uiScale.
// Fixed slots (ChillPill-Shell idea): typing pops one in, backspace shrinks it
// out, and the marks already there are not rebuilt.
Item {
    id: root

    property int count: 0
    property string style: "caelestia"   // caelestia | dots | shapes | pills
    property color color: Theme.text
    property int slots: 12
    // Where the mix of shapes starts: different on every lock.
    property int seed: Math.floor(Math.random() * 20)

    readonly property var looks: ({
        caelestia: { size: 12, slot: 11, gap: 2, kinds: ["circle", "house", "ghost", "capsule", "star"] },
        dots:      { size: 8,  slot: 8,  gap: 5, kinds: ["dot"] },
        shapes:    { size: 12, slot: 11, gap: 2, kinds: ["circle", "squircle", "diamond", "triangle"] },
        pills:     { size: 14, slot: 6,  gap: 5, kinds: ["bar"] }
    })
    readonly property var look: looks[style] ?? looks.caelestia

    // Own drawings in a 16 x 16 box.
    readonly property var paths: ({
        dot: "M8 0 A8 8 0 1 1 8 16 A8 8 0 1 1 8 0 Z",
        circle: "M8 2 A6 6 0 1 1 8 14 A6 6 0 1 1 8 2 Z",
        capsule: "M8 1 C10.2 1 12 2.8 12 5 L12 11 C12 13.2 10.2 15 8 15 C5.8 15 4 13.2 4 11 L4 5 C4 2.8 5.8 1 8 1 Z",
        bar: "M8 0 C9.8 0 11 1.2 11 3 L11 13 C11 14.8 9.8 16 8 16 C6.2 16 5 14.8 5 13 L5 3 C5 1.2 6.2 0 8 0 Z",
        house: "M8 1.5 L14.5 7 L13 7 L13 14 L9.8 14 L9.8 10 L6.2 10 L6.2 14 L3 14 L3 7 L1.5 7 Z",
        // a little wisp with a side tail; the eyes are holes (odd-even fill)
        ghost: "M7.5 1.5 C11 1.5 13 4.3 13 7.5 C13 10.3 13.6 12.2 15.2 13.3 C12.4 15 8.8 14.9 6 13.7 C3.4 12.6 2 10.4 2 7.5 C2 4.3 4 1.5 7.5 1.5 Z "
             + "M5.6 5.4 A1.4 1.4 0 1 1 5.6 8.2 A1.4 1.4 0 1 1 5.6 5.4 Z "
             + "M9.6 5.4 A1.4 1.4 0 1 1 9.6 8.2 A1.4 1.4 0 1 1 9.6 5.4 Z",
        star: "M8 1 L9.9 5.7 L15 6.1 L11.1 9.4 L12.3 14.3 L8 11.6 L3.7 14.3 L4.9 9.4 L1 6.1 L6.1 5.7 Z",
        squircle: "M5 2.5 L11 2.5 Q13.5 2.5 13.5 5 L13.5 11 Q13.5 13.5 11 13.5 L5 13.5 Q2.5 13.5 2.5 11 L2.5 5 Q2.5 2.5 5 2.5 Z",
        diamond: "M8 1.5 L14.5 8 L8 14.5 L1.5 8 Z",
        triangle: "M8 2 L14.5 13.5 L1.5 13.5 Z"
    })

    readonly property int shown: Math.max(0, Math.min(count, slots))
    readonly property real step: look.slot + look.gap

    implicitWidth: slots * step - look.gap
    implicitHeight: 20

    Item {
        id: strip

        width: Math.max(0, root.shown * root.step - root.look.gap)
        height: root.height
        x: (root.width - width) / 2

        Behavior on x { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

        Repeater {
            model: root.slots

            delegate: Item {
                id: mark

                required property int index
                readonly property bool present: index < root.shown
                readonly property string kind: root.look.kinds[(root.seed + index * 3) % root.look.kinds.length]
                property real pop: present ? 1 : 0

                x: index * root.step
                // capsules jump up into place
                y: root.style === "pills" ? (1 - pop) * 7 : 0
                width: root.look.slot
                height: strip.height
                visible: pop > 0.01
                opacity: Math.max(0, Math.min(1, pop * 1.8))

                Behavior on pop {
                    NumberAnimation {
                        duration: mark.present ? Theme.animNormal : Theme.animFast
                        easing.type: mark.present ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 2.2
                    }
                }

                Shape {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    scale: root.look.size / 16 * Math.max(0, mark.pop)
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: root.color
                        fillRule: ShapePath.OddEvenFill
                        strokeColor: root.color
                        strokeWidth: 0.6          // softens the corners
                        joinStyle: ShapePath.RoundJoin

                        PathSvg { path: root.paths[mark.kind] }
                    }
                }
            }
        }
    }
}
