// Procs.qml - the five programs that need the most CPU or RAM, in the popup of that icon. "End" asks once more before it closes one.
// kind: "cpu" | "mem". The list comes from scripts/procs.py and is read only while the popup is open.
import QtQuick
import Quickshell
import Quickshell.Io

Column {
    id: p
    required property var theme
    property string kind: "cpu"
    property var rows: []
    property string sure: ""                 // the program that asks "really?"
    property string ending: ""
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/procs.py"
    width: 280
    spacing: 2

    Process {
        id: listProc
        running: true
        command: ["python3", p.script, "list", p.kind]
        stdout: StdioCollector { onStreamFinished: { try { p.rows = JSON.parse(text) } catch (e) {} } }
        onExited: again.restart()
    }
    Timer { id: again; interval: 1500; onTriggered: listProc.running = true }
    Timer { id: sureTimer; interval: 4000; onTriggered: p.sure = "" }
    Process {
        id: endProc
        onExited: { p.ending = ""; again.stop(); listProc.running = true }
    }
    function end(id) { sure = ""; ending = id; endProc.command = ["python3", script, "end", id]; endProc.running = true }

    Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
    Item { width: 1; height: 4 }
    Repeater {
        model: 5
        delegate: Rectangle {
            id: row
            required property int index
            readonly property var d: p.rows[index] || null
            readonly property bool asks: d !== null && p.sure === d.id
            readonly property bool busy: d !== null && p.ending === d.id
            width: p.width; height: 28
            color: hov.hovered && d !== null ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
            HoverHandler { id: hov }
            Text {
                anchors { left: parent.left; leftMargin: 6; right: value.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: row.d ? row.d.name : (row.index === 0 && p.rows.length === 0 ? "..." : ""); textFormat: Text.PlainText
                color: p.theme.bright; elide: Text.ElideRight
                font.family: p.theme.font; font.pixelSize: p.theme.size - 1
            }
            Text {
                id: value
                anchors { right: end.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: row.d ? row.d.value : ""; color: p.theme.dim
                font.family: p.theme.font; font.pixelSize: p.theme.size - 1
            }
            Rectangle {
                id: end
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 54; height: 22
                readonly property bool can: row.d !== null && row.d.can
                opacity: can ? 1 : 0
                color: row.asks ? p.theme.red : (area.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                border.width: row.asks ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                Text {
                    anchors.centerIn: parent
                    text: row.busy ? "..." : row.asks ? "Sure?" : "End"
                    color: row.asks ? p.theme.bg : p.theme.fg; font.bold: row.asks
                    font.family: p.theme.font; font.pixelSize: p.theme.size - 3
                }
                MouseArea {
                    id: area
                    anchors.fill: parent; hoverEnabled: true; enabled: end.can && p.ending === ""; cursorShape: Qt.PointingHandCursor
                    onClicked: { if (row.asks) p.end(row.d.id); else { p.sure = row.d.id; sureTimer.restart() } }
                }
            }
        }
    }
}
