import QtQuick
import QtQuick.Shapes
import qs.config
import qs.components

// Ring gauge: value 0..1, icon in the middle.
LockCard {
    id: root

    property real value: 0
    property string icon: ""
    property string label: ""

    readonly property real v: Math.max(0, Math.min(1, value))

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: Theme.surfaceHi
            strokeWidth: 4
            fillColor: "transparent"
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: 40; radiusY: 40
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: root.v > 0.85 ? Theme.bad : Theme.accentText
            strokeWidth: 4
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: 40; radiusY: 40
                startAngle: -90; sweepAngle: 360 * root.v
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 2
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            font.pixelSize: 22
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.label
            font.pixelSize: 11
            color: Theme.textDim
        }
    }
}
