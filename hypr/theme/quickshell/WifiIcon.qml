// WifiIcon.qml - the Wi-Fi symbol drawn with shapes: a dot and three arcs that light up with the signal.
// Font independent (so it looks the same with any desktop font) and the same colour as the other icons.
//   level 0 = no connection (all dim), 1 = dot only (weak) ... 4 = dot and all three arcs (strong)
import QtQuick
import QtQuick.Shapes

Item {
    id: w
    property color color: "#a9b1d6"
    property int level: 4
    property real dimAlpha: 0.28
    implicitWidth: 20
    implicitHeight: 16

    readonly property real cx: width / 2
    readonly property real cy: height - 2.5

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.alpha(w.color, w.level > 1 ? 1 : w.dimAlpha)
            strokeWidth: 1.7; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: 4.2; radiusY: 4.2; startAngle: -135; sweepAngle: 90 }
        }
        ShapePath {
            strokeColor: Qt.alpha(w.color, w.level > 2 ? 1 : w.dimAlpha)
            strokeWidth: 1.7; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: 7.800000000000001; radiusY: 7.800000000000001; startAngle: -135; sweepAngle: 90 }
        }
        ShapePath {
            strokeColor: Qt.alpha(w.color, w.level > 3 ? 1 : w.dimAlpha)
            strokeWidth: 1.7; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: w.cx; centerY: w.cy; radiusX: 11.4; radiusY: 11.4; startAngle: -135; sweepAngle: 90 }
        }
    }
    Rectangle {
        width: 3.2; height: 3.2; radius: 1.6
        x: w.cx - width / 2; y: w.cy - height / 2
        color: Qt.alpha(w.color, w.level >= 1 ? 1 : w.dimAlpha)
    }
}
