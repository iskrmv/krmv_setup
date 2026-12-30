// UiBusyBar.qml - a thin bar with a square that runs back and forth: "something is happening, please wait".
// Use it under a button that starts a slow action. It keeps its height when idle so nothing around it jumps.
import QtQuick
import QtQuick.Window

Rectangle {
    id: b
    required property var theme
    property bool running: false

    implicitHeight: 3
    height: 3
    color: Qt.rgba(1, 1, 1, 0.06)
    clip: true

    Rectangle {
        id: runner
        height: parent.height
        width: Math.max(48, b.width * 0.22)
        color: b.theme.icon
        opacity: b.running ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        x: -width
        NumberAnimation on x {
            running: b.running && b.visible && b.Window.window !== null && b.Window.window.visible
            loops: Animation.Infinite
            from: -runner.width; to: b.width
            duration: 950
            easing.type: Easing.InOutCubic
        }
    }
}
