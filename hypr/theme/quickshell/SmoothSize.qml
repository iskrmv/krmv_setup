// SmoothSize.qml - a height that changes smoothly without making the window jump.
// Resizing a window on every frame flickers (the compositor has to answer each time). So the BOX is animated and the WINDOW changes
// only twice: it grows at once before the box grows, and shrinks once after the box has finished shrinking.
//   SmoothSize { id: h; target: col.implicitHeight + 28; shown: rev.alive; motion: theme.motion }
//   PanelWindow { implicitHeight: h.window; ... Rectangle { height: h.size; clip: true } }
import QtQuick

QtObject {
    id: s
    property real target: 0
    property bool shown: false                           // not on the screen: take the new size at once
    property bool motion: true
    property int ms: 200
    property real size: 0                                // the box
    property real window: 0                              // the window
    readonly property bool busy: run.running

    property NumberAnimation run: NumberAnimation {
        target: s; property: "size"; duration: s.ms; easing.type: Easing.OutCubic
        onFinished: s.window = s.target
    }
    function snap() { run.stop(); size = target; window = target }
    onTargetChanged: {
        if (!shown || !motion) { snap(); return }
        run.stop()
        window = Math.max(window, target)
        run.from = size; run.to = target
        run.start()
    }
    onShownChanged: snap()
    Component.onCompleted: snap()
}
