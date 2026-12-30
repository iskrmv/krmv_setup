// AlarmRing.qml - the window that appears when a timer ends or an alarm rings, on the screen you are using.
// Enter / Esc dismiss, S snoozes (as long as chosen in the clock's Alarm tab). It takes the keyboard only while it rings.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: ring
    required property var theme
    required property var engine

    screen: { const f = Hyprland.focusedMonitor; for (const s of Quickshell.screens) if (f && s.name === f.name) return s; return Quickshell.screens[0] }
    visible: rev.alive
    Reveal { id: rev; motion: ring.theme.motion; open: ring.engine.ringing; cut: true }
    WlrLayershell.namespace: "krmv-ui"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: engine.ringing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: 400
    implicitHeight: 220
    color: "transparent"

    Shortcut { sequence: "Escape"; onActivated: ring.engine.dismiss() }
    Shortcut { sequence: "Return"; onActivated: ring.engine.dismiss() }
    Shortcut { sequence: "S"; enabled: ring.engine.ringKind === "alarm"; onActivated: ring.engine.snooze() }

    Rectangle {
        anchors.fill: parent
        opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy
        color: ring.theme.surface
        border.width: 1
        border.color: ring.theme.icon

        ColumnLayout {
            anchors { fill: parent; margins: 20 }
            spacing: 10

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: ring.engine.ringKind === "timer" ? "\uf252" : "\uf0f3"
                color: ring.theme.icon
                font.family: ring.theme.font; font.pixelSize: 40
                SequentialAnimation on opacity {
                    running: ring.engine.ringing; loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 500 }
                    NumberAnimation { to: 1; duration: 500 }
                }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: 360
                elide: Text.ElideRight
                text: ring.engine.ringTitle
                color: ring.theme.fg; font.bold: true
                font.family: ring.theme.font; font.pixelSize: ring.theme.size + 4
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: ring.engine.ringSub
                color: ring.theme.dim
                font.family: ring.theme.font; font.pixelSize: ring.theme.size
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12
                PanelButton { theme: ring.theme; text: "Snooze " + ring.engine.snoozeMin + " min (S)"; visible: ring.engine.ringKind === "alarm"; onClicked: ring.engine.snooze() }
                PanelButton { theme: ring.theme; text: "Dismiss (Enter)"; accent: true; onClicked: ring.engine.dismiss() }
            }
        }
    }
}
