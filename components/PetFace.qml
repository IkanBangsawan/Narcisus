import QtQuick

// Mochi: a squat dumpling with a sprout on top, drawn four ways.
// Only plain rectangles, only the chosen style is instantiated, no timers.
// Designed on a 96 x 96 box; use `scale` to resize.
Item {
    id: root

    property string style: "creature"   // creature | plush | paper | pixel
    property real eyeOpen: 1            // 1 = open, 0 = closed (blink)
    property real mood: 1               // 0..1

    width: 96
    height: 96

    readonly property color ink: "#2b2233"

    Loader {
        anchors.fill: parent
        sourceComponent: root.style === "plush" ? plush
            : root.style === "paper" ? paper
            : root.style === "pixel" ? pixel : creature
    }

    // Soft and glossy
    Component {
        id: creature
        Item {
            // Sprout
            Rectangle { x: 47; y: 12; width: 3; height: 18; radius: 1.5; color: "#4f9d63" }
            Rectangle { x: 49; y: 8; width: 20; height: 11; radius: 5.5; rotation: -22; color: "#72c785" }

            Rectangle {
                x: 8; y: 26; width: 80; height: 64
                topLeftRadius: 38; topRightRadius: 38
                bottomLeftRadius: 24; bottomRightRadius: 24
                color: "#ffd9c2"
            }
            Rectangle { x: 22; y: 34; width: 18; height: 9; radius: 4.5; rotation: -25; color: "#fff1e6" }

            Eye { x: 31; y: 52; w: 8; h: 11; open: root.eyeOpen }
            Eye { x: 57; y: 52; w: 8; h: 11; open: root.eyeOpen }
            Rectangle { x: 18; y: 66; width: 12; height: 7; radius: 3.5; color: "#ff9a9a"; opacity: 0.6 }
            Rectangle { x: 66; y: 66; width: 12; height: 7; radius: 3.5; color: "#ff9a9a"; opacity: 0.6 }
            Mouth { x: 41; y: 64; mood: root.mood }
        }
    }

    // Stuffed toy: feet, seam and a patch
    Component {
        id: plush
        Item {
            Rectangle { x: 46; y: 14; width: 4; height: 16; radius: 2; color: "#7fae86" }
            Rectangle { x: 30; y: 10; width: 18; height: 12; radius: 6; rotation: 20; color: "#9bcba1" }
            Rectangle { x: 48; y: 10; width: 18; height: 12; radius: 6; rotation: -20; color: "#9bcba1" }

            Rectangle { x: 16; y: 80; width: 22; height: 14; radius: 7; color: "#d98fa6" }
            Rectangle { x: 58; y: 80; width: 22; height: 14; radius: 7; color: "#d98fa6" }
            Rectangle { x: 10; y: 26; width: 76; height: 62; radius: 30; color: "#efadc0" }

            // Seam
            Repeater {
                model: 5
                delegate: Rectangle {
                    required property int index
                    x: 47; y: 29 + index * 4
                    width: 2; height: 2
                    color: "#a8637a"
                }
            }
            // Patch
            Rectangle { x: 64; y: 70; width: 14; height: 12; radius: 3; rotation: 14; color: "#f7d58b" }

            Eye { x: 30; y: 52; w: 9; h: 9; open: root.eyeOpen }
            Eye { x: 57; y: 52; w: 9; h: 9; open: root.eyeOpen }
            Mouth { x: 41; y: 62; mood: root.mood }
        }
    }

    // Folded paper: flat facets
    Component {
        id: paper
        Item {
            Rectangle { x: 46; y: 8; width: 18; height: 18; topRightRadius: 18; bottomLeftRadius: 18; color: "#a9c98b" }
            Rectangle { x: 46; y: 20; width: 2; height: 12; color: "#7f9c66" }

            Rectangle { x: 14; y: 30; width: 68; height: 58; radius: 6; color: "#f4eddc" }
            Rectangle { x: 48; y: 30; width: 34; height: 58; topRightRadius: 6; bottomRightRadius: 6; color: "#e6dcc3" }
            // Folded corner
            Rectangle { x: 70; y: 76; width: 12; height: 12; color: "#cdbf9d" }

            Eye { x: 30; y: 50; w: 7; h: 10; open: root.eyeOpen }
            Eye { x: 59; y: 50; w: 7; h: 10; open: root.eyeOpen }
            Mouth { x: 41; y: 64; mood: root.mood }
        }
    }

    // 8-bit
    Component {
        id: pixel
        Item {
            id: art
            readonly property var map: [
                "......gg....",
                ".....g......",
                "...bbbbbb...",
                "..bhbbbbbb..",
                ".bhbbbbbbbb.",
                ".bbbbbbbbbb.",
                ".bbbbbbbbbb.",
                ".bbbbbbbbbb.",
                ".bbbbbbbbbb.",
                "..ss....ss.."
            ]
            readonly property var colors: ({ g: "#7ddc8b", b: "#8fd3f4", h: "#e3f6ff", s: "#5ba6cb" })

            Repeater {
                model: 120
                delegate: Rectangle {
                    required property int index
                    readonly property string c: art.map[Math.floor(index / 12)][index % 12]
                    x: (index % 12) * 8
                    y: 10 + Math.floor(index / 12) * 8
                    width: 8; height: 8
                    visible: c !== "."
                    color: art.colors[c] ?? "transparent"
                }
            }

            Eye { x: 32; y: 50; w: 8; h: 8; square: true; open: root.eyeOpen }
            Eye { x: 56; y: 50; w: 8; h: 8; square: true; open: root.eyeOpen }
            Rectangle { x: 40; y: root.mood > 0.45 ? 66 : 74; width: 16; height: 8; color: root.ink }
        }
    }

    // Keeps its place while blinking: the height shrinks around the center.
    component Eye: Item {
        id: eye
        property real w: 8
        property real h: 10
        property bool square: false
        property real open: 1
        width: w
        height: h

        Rectangle {
            anchors.centerIn: parent
            width: eye.w
            height: Math.max(2, eye.h * eye.open)
            radius: eye.square ? 0 : eye.w / 2
            color: "#2b2233"
        }
    }

    // Smile, flat or small frown depending on mood.
    component Mouth: Item {
        id: mouth
        property real mood: 1
        width: 14
        height: 8

        Rectangle {
            width: 14
            height: mouth.mood > 0.45 ? 8 : 3
            y: mouth.mood > 0.2 ? 0 : 3
            bottomLeftRadius: mouth.mood > 0.45 ? 7 : 1
            bottomRightRadius: mouth.mood > 0.45 ? 7 : 1
            color: "#2b2233"
        }
    }
}
