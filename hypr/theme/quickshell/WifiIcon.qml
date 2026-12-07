// WifiIcon.qml - the Wi-Fi symbol drawn with shapes: a dot and three arcs that light up with the signal.
// Font independent (so it looks the same with any desktop font) and the same colour as the other icons.
//   level 0 = no connection (all dim), 1 = dot only (weak) ... 4 = dot and all three arcs (strong)
//   off = Wi-Fi is switched off: the same symbol, dimmed, with a slash through it (drawn, so it is easy to see - the old off glyph was
//   the darkest thing in the bar)
import QtQuick
import QtQuick.Shapes

Item {
    id: w
    property color color: "#a9b1d6"
    property int level: 4
    property bool off: false
    property color cutColor: "#1a1b26"             // the bar's background: the slash is cut out of the arcs with it
    property real dimAlpha: (level === 0 || off) ? 0.5 : 0.28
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
    Shape {                                        // the slash (Wi-Fi off)
        visible: w.off
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {                                // a wider stroke in the background colour cuts a gap in the arcs
            strokeColor: w.cutColor; strokeWidth: 4; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            startX: 2.5; startY: 1.5
            PathLine { x: w.width - 2.5; y: w.height - 0.5 }
        }
        ShapePath {
            strokeColor: w.color; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            startX: 2.5; startY: 1.5
            PathLine { x: w.width - 2.5; y: w.height - 0.5 }
        }
    }
    Rectangle {
        width: 3.2; height: 3.2; radius: 1.6
        x: w.cx - width / 2; y: w.cy - height / 2
        color: Qt.alpha(w.color, w.level >= 1 ? 1 : w.dimAlpha)
    }
}
