// DesktopClock.qml - the desktop clock window: above the wallpaper, below your windows.
// Move it: double-click it (or press SUPER + SHIFT + W), drag it where you want it, press Enter. The place is remembered.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: widget
    property int posX: -1                    // -1 = default place (right of the middle, a little above it, like docs/concept.png)
    property int posY: -1
    // options (Settings > Widgets > Clock widget)
    property bool showDay: true
    property bool showDate: true
    property bool use24Hour: true
    property bool withDecor: true
    property real sizeScale: 1.0
    // The default place is given for the MIDDLE of the clock, as a part of the screen: it fits every resolution, and a long day name
    // (WEDNESDAY) grows to both sides.
    readonly property int defaultX: Math.max(0, Math.min(screen.width - width, Math.round(screen.width * 0.705 - width / 2)))
    readonly property int defaultY: Math.max(0, Math.round(screen.height * 0.415 - height / 2))
    readonly property int curX: posX >= 0 ? posX : defaultX
    readonly property int curY: posY >= 0 ? posY : defaultY
    signal moveRequested()

    screen: Quickshell.screens[0]
    anchors { left: true; top: true }
    margins { left: curX; top: curY }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    implicitWidth: face.implicitWidth
    implicitHeight: face.implicitHeight
    color: "transparent"

    ClockFace {
        id: face; anchors.fill: parent
        showDay: widget.showDay; showDate: widget.showDate; use24Hour: widget.use24Hour
        timeDecor: widget.withDecor ? "-" : ""; sizeScale: widget.sizeScale
    }
    MouseArea { anchors.fill: parent; onDoubleClicked: widget.moveRequested() }
}
