// BatteryIcon.qml - a battery drawn with rectangles: an outline, the little terminal, and a bar that shows the charge.
// Font independent, so the low-battery warning always has a proper icon (the theme's battery icons were often missing).
// The colour follows the charge: normal, amber at 20 % or less, red at 10 % or less.
import QtQuick
import QtQuick.Shapes

Item {
    id: b
    property real level: 100                       // 0..100
    property color color: "#7dcfff"
    property color amber: "#e0af68"
    property color red: "#f7768e"
    property bool charging: false                  // draws a lightning bolt over the charge
    property color boltColor: "#1a1b26"            // the colour of the bolt: the bar's background, so it cuts through the bar
    readonly property color tint: level <= 10 ? red : (level <= 20 ? amber : color)
    implicitWidth: 30
    implicitHeight: 16

    Rectangle {                                    // body
        id: body
        x: 0; y: 0; width: parent.width - 4; height: parent.height
        color: "transparent"; radius: 2
        border.width: 2; border.color: b.tint
        Rectangle {                                // the charge
            x: 4; y: 4; height: parent.height - 8; radius: 1
            width: Math.max(3, (parent.width - 8) * Math.max(0, Math.min(100, b.level)) / 100)
            color: b.tint
        }
    }
    Shape {                                        // the lightning bolt
        visible: b.charging
        anchors.fill: body
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: b.tint; strokeWidth: 1; fillColor: b.boltColor      // outlined, so it shows on the empty part too
            startX: body.width * 0.56; startY: body.height * 0.12
            PathLine { x: body.width * 0.30; y: body.height * 0.56 }
            PathLine { x: body.width * 0.48; y: body.height * 0.56 }
            PathLine { x: body.width * 0.42; y: body.height * 0.90 }
            PathLine { x: body.width * 0.70; y: body.height * 0.44 }
            PathLine { x: body.width * 0.52; y: body.height * 0.44 }
        }
    }
    Rectangle {                                    // the terminal on the right
        x: body.width; y: (parent.height - height) / 2
        width: 4; height: 6; radius: 1; color: b.tint
    }
}
