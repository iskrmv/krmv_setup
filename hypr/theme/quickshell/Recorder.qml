// Recorder.qml - the screen recorder: the panel in which you choose what to record (SUPER + SHIFT + R), and the frame around the
// area while it is being recorded. The recording itself is scripts/record.sh; the red dot with the time is a chip in shell.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: rec
    required property var theme
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/record.sh"

    property bool active: false          // a recording is running
    property real startedAt: 0           // seconds since 1970
    property int seconds: 0
    property string area: ""             // "x,y WxH", or "" = a whole screen
    readonly property string time: {
        const p = n => (n < 10 ? "0" : "") + n
        const h = Math.floor(seconds / 3600)
        return (h > 0 ? h + ":" : "") + p(Math.floor(seconds / 60) % 60) + ":" + p(seconds % 60)
    }

    property bool open: false
    property string what: "area"
    property string sound: "off"

    function toggle() { if (active) stop(); else if (open) open = false; else getProc.running = true }
    function stop() { Quickshell.execDetached(["sh", script, "stop"]) }
    function start() { open = false; startTimer.restart() }
    Timer { id: startTimer; interval: 220; onTriggered: Quickshell.execDetached(["sh", rec.script, "start", rec.what, rec.sound]) }     // the panel must not be in the video

    Process {
        id: getProc
        command: ["sh", rec.script, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const w = text.trim().split(" ")
                rec.what = w[0] === "screen" ? "screen" : "area"
                rec.sound = ["computer", "mic", "both"].indexOf(w[1]) >= 0 ? w[1] : "off"
                rec.open = true
            }
        }
    }
    Process {
        id: statusProc
        running: true                    // the bar was restarted in the middle of a recording
        command: ["sh", rec.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.trim().match(/^(\d+) (.*)$/)
                if (m) { rec.startedAt = Number(m[1]); rec.area = m[2] === "screen" ? "" : m[2]; rec.tick() }
                rec.active = m !== null
            }
        }
    }
    function tick() { seconds = Math.max(0, Math.floor(Date.now() / 1000 - startedAt)) }
    Timer { interval: 1000; repeat: true; running: rec.active; onTriggered: rec.tick() }

    IpcHandler {
        target: "recorder"
        function panel(): void { rec.toggle() }
        function refresh(): void { statusProc.running = false; statusProc.running = true }
    }

    // ---- the panel ----
    PanelWindow {
        id: win
        screen: { const f = Hyprland.focusedMonitor; return Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0] }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "krmv-ui"
        WlrLayershell.keyboardFocus: rec.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        visible: rev.alive
        Reveal { id: rev; theme: rec.theme; open: rec.open }

        Shortcut { sequence: "Escape"; onActivated: rec.open = false }
        Shortcut { sequences: ["Return", "Enter"]; onActivated: rec.start() }
        MouseArea { anchors.fill: parent; onClicked: rec.open = false }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 110 }
            width: Math.ceil(line.implicitWidth) + 32; height: 66
            color: rec.theme.surface
            border.width: 1; border.color: rec.theme.muted
            opacity: rev.v; scale: rev.scale; transformOrigin: Item.Bottom; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
            MouseArea { anchors.fill: parent }

            RowLayout {
                id: line
                anchors.centerIn: parent
                spacing: 16
                UiSegment {
                    theme: rec.theme; current: rec.what
                    options: [ { label: "Area", value: "area" }, { label: "Screen", value: "screen" } ]
                    onPicked: v => rec.what = v
                }
                Rectangle { implicitWidth: 1; implicitHeight: 30; color: rec.theme.muted }
                Text { text: rec.sound === "off" ? "\uf026" : "\uf028"; color: rec.theme.icon; Layout.preferredWidth: 18; font.family: rec.theme.font; font.pixelSize: rec.theme.size + 2 }
                UiSegment {
                    Layout.leftMargin: -8
                    theme: rec.theme; current: rec.sound
                    options: [ { label: "No sound", value: "off" }, { label: "Computer", value: "computer" }, { label: "Microphone", value: "mic" }, { label: "Both", value: "both" } ]
                    onPicked: v => rec.sound = v
                }
                Rectangle { implicitWidth: 1; implicitHeight: 30; color: rec.theme.muted }
                UiButton { theme: rec.theme; kind: "danger"; icon: "\uf111"; text: "Record"; onClicked: rec.start() }
            }
        }
    }

    // ---- the frame: it lies just outside the area, so it is not in the video ----
    readonly property var box: { const m = area.match(/^(-?\d+),(-?\d+) (\d+)x(\d+)$/); return m ? { x: +m[1], y: +m[2], w: +m[3], h: +m[4] } : null }
    Variants {
        model: rec.active && rec.box !== null ? Quickshell.screens.filter(s => rec.box.x >= s.x && rec.box.x < s.x + s.width && rec.box.y >= s.y && rec.box.y < s.y + s.height) : []
        delegate: Component {
            PanelWindow {
                id: frame
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "krmv-frame"
                color: "transparent"
                mask: Region {}
                Rectangle {
                    visible: rec.box !== null
                    x: rec.box ? rec.box.x - frame.modelData.x - 4 : 0; y: rec.box ? rec.box.y - frame.modelData.y - 4 : 0
                    width: rec.box ? rec.box.w + 8 : 0; height: rec.box ? rec.box.h + 8 : 0
                    color: "transparent"
                    border.width: 2; border.color: rec.theme.red
                }
            }
        }
    }
}
