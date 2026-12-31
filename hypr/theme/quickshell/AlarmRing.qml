// AlarmRing.qml - the card that appears under the bar when a timer ends, an alarm rings or a reminder is due.
// It never takes the keyboard, so nothing you type (or play) is interrupted: click a button, or press SUPER + C to stop it.
// It stays until you answer; when several are due they wait in line.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: ring
    required property var theme
    required property var engine
    property var shown: ({ kind: "alarm", title: "", sub: "" })              // kept while the card fades out
    readonly property var now: engine.queue.length > 0 ? engine.queue[0] : null
    onNowChanged: if (now) shown = now

    screen: { const f = Hyprland.focusedMonitor; for (const s of Quickshell.screens) if (f && s.name === f.name) return s; return Quickshell.screens[0] }
    visible: rev.alive
    Reveal { id: rev; theme: ring.theme; open: ring.engine.ringing }
    WlrLayershell.namespace: "krmv-ui"
    WlrLayershell.layer: WlrLayer.Overlay                                   // also above a full-screen window
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true }
    margins { top: 44 }
    implicitWidth: 380
    implicitHeight: col.implicitHeight + 28
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
        color: ring.theme.surface
        border.width: 1
        border.color: ring.theme.icon

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    Layout.preferredWidth: 44; Layout.preferredHeight: 44; Layout.alignment: Qt.AlignTop
                    color: Qt.alpha(ring.theme.icon, 0.14)
                    border.width: 1; border.color: ring.theme.icon
                    Text {
                        anchors.centerIn: parent
                        text: ring.shown.kind === "timer" ? "\uf252" : (ring.shown.kind === "reminder" ? "\uf073" : "\uf0f3")
                        color: ring.theme.icon
                        font.family: ring.theme.font; font.pixelSize: 20
                        SequentialAnimation on opacity {
                            running: ring.engine.loud && ring.theme.motion; loops: Animation.Infinite; alwaysRunToEnd: true
                            NumberAnimation { to: 0.35; duration: 500 }
                            NumberAnimation { to: 1; duration: 500 }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: ring.shown.title; textFormat: Text.PlainText
                        wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                        color: ring.theme.bright; font.bold: true
                        font.family: ring.theme.font; font.pixelSize: ring.theme.size
                    }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: (ring.shown.kind === "timer" ? "Timer" : ring.shown.kind === "reminder" ? "Reminder" : "Alarm") + "  " + ring.shown.sub
                        color: ring.theme.dim
                        font.family: ring.theme.font; font.pixelSize: ring.theme.size - 2
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignTop
                    visible: ring.engine.queue.length > 1
                    text: "+" + (ring.engine.queue.length - 1)
                    color: ring.theme.dim; font.family: ring.theme.font; font.pixelSize: ring.theme.size - 2
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8; uniformCellSizes: true
                UiButton { Layout.fillWidth: true; theme: ring.theme; text: "Snooze " + ring.engine.snoozeMin + " min"; onClicked: ring.engine.snooze() }
                UiButton { Layout.fillWidth: true; theme: ring.theme; kind: "primary"; text: ring.shown.kind === "reminder" ? "Done" : "Stop"; onClicked: ring.engine.dismiss() }
            }
        }
    }
}
