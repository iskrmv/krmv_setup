// PhoneShare.qml - send files to a phone and get files from it over Wi-Fi: scan the code, the phone's browser does the rest.
// The server is scripts/phone-share.py. Opened by SUPER + SHIFT + F, from Settings > Devices, from the launcher ("Send to phone")
// and from yazi (select files, O). Closing the window leaves a running transfer alone; Stop ends the sharing.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: ph
    required property var theme
    property bool open: false
    property var st: ({ on: false, url: "", rows: [], files: [], got: [], dir: "" })
    property bool failed: false
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/phone-share.py"

    function show() { failed = false; open = true; run(["start"]) }
    function toggle() { if (open) open = false; else show() }
    function run(args) { queue = queue.concat([args]); if (!cmd.running) next() }
    property var queue: []
    function next() {
        if (queue.length === 0) { stProc.running = true; return }
        const a = queue[0]; queue = queue.slice(1)
        cmd.command = ["python3", script].concat(a); cmd.running = true
    }
    function stop() { open = false; run(["stop"]) }
    function pick() { open = false; Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/run-in-terminal.sh", "python3", script, "pick"]) }

    Process { id: cmd; onExited: (code, status) => { if (cmd.command[2] === "start") ph.failed = code !== 0; ph.next() } }
    Process {
        id: stProc
        command: ["python3", ph.script, "state"]
        stdout: StdioCollector { onStreamFinished: { try { ph.st = JSON.parse(text) } catch (e) { console.warn("phone share: " + e) } } }
    }
    Timer { interval: 1500; repeat: true; running: ph.open; onTriggered: if (!cmd.running) stProc.running = true }

    IpcHandler {
        target: "phone"
        function open(): void { ph.show() }
        function toggle(): void { ph.toggle() }
    }

    PanelWindow {
        screen: { const f = Hyprland.focusedMonitor; return Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0] }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "krmv-ui"
        WlrLayershell.keyboardFocus: ph.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        visible: rev.alive
        Reveal { id: rev; theme: ph.theme; open: ph.open }
        Shortcut { sequence: "Escape"; onActivated: ph.open = false }
        MouseArea { anchors.fill: parent; onClicked: ph.open = false }

        Rectangle {
            id: box
            anchors.centerIn: parent
            width: 720; height: 420
            color: ph.theme.surface
            border.width: 1; border.color: drop.containsDrag ? ph.theme.icon : ph.theme.muted
            opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
            MouseArea { anchors.fill: parent }
            DropArea {                                          // files can also be dropped here from a file manager
                id: drop
                anchors.fill: parent
                onDropped: e => { const l = []; for (const u of e.urls) { const s = String(u); if (s.indexOf("file://") === 0) l.push(decodeURIComponent(s.substring(7))) }
                                  if (l.length > 0) { e.accept(); ph.run(["add"].concat(l)) } }
            }

            RowLayout {
                anchors { fill: parent; margins: 24 }
                spacing: 28
                // ---- left: the code
                ColumnLayout {
                    Layout.preferredWidth: 236; Layout.maximumWidth: 236; Layout.fillHeight: true
                    spacing: 12
                    QrCode { visible: ph.st.on; size: 236; rows: ph.st.rows || [] }
                    Rectangle {
                        visible: !ph.st.on
                        implicitWidth: 236; implicitHeight: 236; color: Qt.rgba(1, 1, 1, 0.04)
                        Text {
                            anchors.centerIn: parent; width: 190; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                            text: ph.failed ? "Connect to the Wi-Fi first" : "..."; color: ph.theme.dim
                            font.family: ph.theme.font; font.pixelSize: ph.theme.size
                        }
                    }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.Wrap
                        text: "Scan with the phone's camera. Both have to be in the same Wi-Fi."; color: ph.theme.dim
                        font.family: ph.theme.font; font.pixelSize: ph.theme.size - 2
                    }
                    Text {
                        visible: ph.st.on
                        Layout.fillWidth: true; wrapMode: Text.WrapAnywhere
                        text: ph.st.url; color: ph.theme.fg
                        font.family: ph.theme.font; font.pixelSize: ph.theme.size - 3
                    }
                    Item { Layout.fillHeight: true }
                }
                // ---- right: the files
                ColumnLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "To the phone"; color: ph.theme.bright; font.bold: true; font.family: ph.theme.font; font.pixelSize: ph.theme.size + 1 }
                        UiButton { theme: ph.theme; kind: "primary"; icon: "\uf067"; text: "Add files"; active: !ph.failed; onClicked: ph.pick() }
                    }
                    ListView {
                        id: list
                        Layout.fillWidth: true; Layout.fillHeight: true
                        clip: true; spacing: 4; boundsBehavior: Flickable.StopAtBounds
                        model: ph.st.files
                        delegate: Rectangle {
                            id: fr
                            required property var modelData
                            required property int index
                            width: list.width; height: 32; color: Qt.rgba(1, 1, 1, 0.04)
                            Text { anchors { left: parent.left; leftMargin: 10; right: sz.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                   text: fr.modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: ph.theme.bright
                                   font.family: ph.theme.font; font.pixelSize: ph.theme.size - 1 }
                            Text { id: sz; anchors { right: x.left; verticalCenter: parent.verticalCenter }
                                   text: fr.modelData.size; color: ph.theme.dim; font.family: ph.theme.font; font.pixelSize: ph.theme.size - 2 }
                            Text { id: x; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                   width: 34; horizontalAlignment: Text.AlignHCenter; text: "\u2715"; color: xa.containsMouse ? ph.theme.red : ph.theme.dim
                                   font.family: ph.theme.font; font.pixelSize: ph.theme.size - 1
                                   MouseArea { id: xa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ph.run(["remove", String(fr.index)]) } }
                        }
                        Text {
                            anchors.centerIn: parent; visible: list.count === 0
                            text: "No files yet"; color: ph.theme.dim; font.family: ph.theme.font; font.pixelSize: ph.theme.size - 1
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.rgba(1, 1, 1, 0.08) }
                    Text { text: "From the phone"; color: ph.theme.bright; font.bold: true; font.family: ph.theme.font; font.pixelSize: ph.theme.size + 1 }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideMiddle; textFormat: Text.PlainText
                        text: ph.st.got.length === 0 ? "Arrives in " + ph.st.dir.replace(Quickshell.env("HOME"), "~")
                              : ph.st.got[ph.st.got.length - 1] + (ph.st.got.length > 1 ? "  and " + (ph.st.got.length - 1) + " more" : "")
                        color: ph.st.got.length === 0 ? ph.theme.dim : ph.theme.icon
                        font.family: ph.theme.font; font.pixelSize: ph.theme.size - 1
                    }
                    RowLayout {
                        Layout.fillWidth: true; Layout.topMargin: 6; spacing: 8
                        UiButton { theme: ph.theme; text: "Open the folder"; onClicked: { ph.open = false; Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/open-default.sh", "files", ph.st.dir]) } }
                        Item { Layout.fillWidth: true }
                        UiButton { theme: ph.theme; kind: "danger"; text: "Stop sharing"; active: ph.st.on; onClicked: ph.stop() }
                    }
                }
            }
        }
    }
}
