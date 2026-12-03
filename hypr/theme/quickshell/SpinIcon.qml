// SpinIcon.qml - the scan / refresh button of the Wi-Fi and Bluetooth panels.
// Drawn with shapes and turned around its true centre (a font glyph is not centred in its box, which made it wobble).
//   kind "refresh": circular arrows (Wi-Fi rescan)       kind "search": a magnifier that becomes a spinner while scanning (Bluetooth)
// While `spinning` it turns; when it stops it finishes the turn it is in, so it never jumps back. The hit area does not turn.
import QtQuick
import QtQuick.Shapes

Item {
    id: t
    required property var theme
    property string kind: "refresh"
    property bool spinning: false
    signal clicked()

    width: 26; height: 26                                 // fixed box: the icon never changes the layout
    readonly property color tint: spinning ? theme.icon : (area.containsMouse ? theme.icon : theme.fg)

    Rectangle {                                           // hover / press feedback
        anchors.fill: parent; radius: 3
        color: Qt.rgba(1, 1, 1, area.pressed ? 0.14 : (area.containsMouse ? 0.07 : 0))
        Behavior on color { ColorAnimation { duration: 90 } }
    }

    Item {
        id: rotor
        anchors.centerIn: parent
        width: 16; height: 16
        scale: area.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 70 } }

        // circular arrows (idle icon of "refresh", and the spinner of "search")
        Shape {
            id: ring
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: (t.kind === "refresh" || t.spinning) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            ShapePath {
                strokeColor: t.tint; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 8; centerY: 8; radiusX: 6; radiusY: 6; startAngle: -20; sweepAngle: t.kind === "refresh" ? 290 : 250 }
            }
            ShapePath {                                   // arrow head at the end of the arc (refresh only)
                strokeWidth: -1; fillColor: t.kind === "refresh" ? t.tint : "transparent"
                startX: 14.2; startY: 4.4
                PathLine { x: 14.2; y: 9.4 }
                PathLine { x: 9.6; y: 7.4 }
            }
        }
        // magnifier (idle icon of "search")
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: (t.kind === "search" && !t.spinning) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            ShapePath {
                strokeColor: t.tint; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 6.6; centerY: 6.6; radiusX: 4.6; radiusY: 4.6; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: t.tint; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                startX: 10.2; startY: 10.2
                PathLine { x: 14.4; y: 14.4 }
            }
        }
    }

    // turning: round and round while scanning; on stop finish the current turn smoothly
    NumberAnimation { id: loop; target: rotor; property: "rotation"; from: 0; to: 360; duration: 850; loops: Animation.Infinite }
    NumberAnimation { id: finish; target: rotor; property: "rotation"; easing.type: Easing.OutQuad
        onFinished: rotor.rotation = 0 }
    onSpinningChanged: {
        if (spinning) { finish.stop(); loop.from = rotor.rotation % 360; loop.to = loop.from + 360; loop.restart() }
        else {
            loop.stop()
            const cur = rotor.rotation % 360
            finish.from = cur; finish.to = 360; finish.duration = Math.max(120, (360 - cur) / 360 * 700)
            finish.restart()
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: t.clicked()
    }
}
