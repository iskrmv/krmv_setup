// NetPanel.qml - Wi-Fi panel: network list, pick a network, connect with a password.
// The panel has a FIXED size and its list is updated in place, so nothing jumps around.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: panel
    property bool open: false                 // shell.qml: should the panel be shown?
    property bool cut: false                  // another panel takes its place
    required property var theme
    property bool wifiOn: false
    property bool ethernet: false
    signal closeRequested()
    signal powerChanged(bool on)

    property var saved: []
    property string selected: ""
    property string status: ""
    property bool busy: false
    property string lastPw: ""
    property bool spinHold: false                     // keeps the spinner visible long enough to notice
    readonly property bool scanning: rescanProc.running || spinHold

    anchors { top: true; right: true }
    margins { top: 38; right: 12 }
    exclusionMode: ExclusionMode.Ignore
    focusable: open                           // while it fades out the keyboard is already back in your window
    WlrLayershell.namespace: "krmv-ui"         // drawn and animated here: Hyprland adds no second animation (conf/rules.lua)
    visible: rev.alive
    Reveal { id: rev; theme: panel.theme; open: panel.open; cut: panel.cut }
    implicitWidth: 340
    implicitHeight: boxSize.window
    SmoothSize { id: boxSize; target: Math.ceil(col.implicitHeight) + 28; shown: rev.alive; motion: panel.theme.motion }
    color: "transparent"

    property string sharing: ""               // the network whose QR code is shown
    onOpenChanged: if (open) { sharing = ""; qr.clear(); selected = ""; status = ""; refreshNow() }

    function refresh() { savedProc.running = true; if (!listProc.running) { listProc.quick = false; listProc.running = true } }
    // Opening the panel: first what NetworkManager already knows (at once), then a real look around (that takes a few seconds)
    function refreshNow() {
        savedProc.running = true
        if (listProc.running) return
        listProc.quick = true; listProc.running = true
    }
    function rescan() {
        if (!wifiOn || scanning) return
        spinHold = true
        spinTimer.restart()
        rescanProc.running = true
    }
    // connecting goes through scripts/wifi.sh: a time limit on every step, and a click on another network
    // while one is still connecting simply switches to the new one (no waiting, no frozen panel)
    function connectTo(ssid, pw) {
        busy = true; status = "Connecting to " + ssid + "..."; lastPw = pw
        connProc.ssid = ssid
        if (connProc.running) connProc.running = false
        connProc.command = ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/wifi.sh", "join", ssid, pw]
        connProc.running = true
    }
    function pick(n) {
        if (n.active) {
            connProc.ssid = n.ssid; lastPw = ""; status = "Disconnecting..."
            downProc.command = ["nmcli", "connection", "down", "id", n.ssid]; downProc.running = true; return
        }
        const open = (n.security === "" || n.security === "--")
        if (open || saved.indexOf(n.ssid) >= 0) { selected = ""; connectTo(n.ssid, "") }
        else { selected = n.ssid; pw.text = ""; pw.forceActiveFocus() }
    }
    // Update the list model in place (no reset, so the scroll position and layout stay put)
    function syncModel(arr) {
        for (let i = 0; i < arr.length; i++) {
            if (i < netModel.count) netModel.set(i, arr[i]); else netModel.append(arr[i])
        }
        while (netModel.count > arr.length) netModel.remove(netModel.count - 1)
    }

    Shortcut { sequence: "Escape"; onActivated: panel.closeRequested() }
    // Closes when you click outside the panel
    HyprlandFocusGrab { windows: [panel]; active: panel.open; onCleared: panel.closeRequested() }

    ListModel { id: netModel }

    Process {
        id: savedProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                text.trim().split("\n").forEach(l => {
                    if (l.endsWith(":802-11-wireless")) out.push(l.slice(0, -16).replace(/\\:/g, ":"))
                })
                panel.saved = out
            }
        }
    }
    Process {
        id: listProc
        property bool quick: false
        command: ["nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "dev", "wifi", "list", "--rescan", quick ? "no" : "auto"]
        onExited: if (quick) Qt.callLater(panel.refresh)
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {}
                text.trim().split("\n").forEach(line => {
                    const p = line.split(":")
                    if (p.length < 4) return
                    const ssid = p.slice(3).join(":").replace(/\\:/g, ":")
                    if (!ssid) return
                    const n = { ssid: ssid, strength: parseInt(p[1]) || 0, security: p[2], active: p[0] === "*" }
                    const old = map[ssid]
                    if (!old || n.active || (!old.active && n.strength > old.strength)) map[ssid] = n
                })
                const arr = Object.keys(map).map(k => map[k])
                arr.sort((a, b) => (b.active - a.active) || (b.strength - a.strength) || a.ssid.localeCompare(b.ssid))
                panel.syncModel(arr)
            }
        }
    }
    Process {
        id: connProc
        property string ssid: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return             // stopped because another network was clicked
                let r = { ok: false, msg: "No answer from NetworkManager.", needPassword: false }
                try { r = JSON.parse(text) } catch (e) {}
                panel.busy = false
                if (r.ok) { panel.status = r.msg; panel.selected = "" }
                else if (r.needPassword) {
                    panel.status = "Error: " + r.msg
                    panel.selected = connProc.ssid
                    pw.text = ""
                    pw.forceActiveFocus()
                } else panel.status = "Error: " + r.msg
                panel.refresh()
            }
        }
    }
    Process { id: downProc; onExited: { panel.status = ""; panel.refresh() } }
    Process { id: powerProc; onExited: refreshTimer.start() }
    Process { id: rescanProc; command: ["nmcli", "dev", "wifi", "rescan"]; onExited: panel.refresh() }
    Timer { id: spinTimer; interval: 1200; onTriggered: panel.spinHold = false }
    Timer { id: refreshTimer; interval: 1500; onTriggered: panel.refresh() }
    Timer { interval: 8000; running: panel.open; repeat: true; onTriggered: if (!panel.busy) panel.refresh() }

    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: boxSize.size
        clip: true
        opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
        color: panel.theme.surface
        border.color: panel.theme.muted
        border.width: 1

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                Text { text: "\uf1eb  Wi-Fi"; color: panel.theme.icon; font.family: panel.theme.font; font.pixelSize: panel.theme.size + 1; font.bold: true }
                Item { Layout.fillWidth: true }
                SpinIcon {
                    theme: panel.theme
                    kind: "refresh"
                    spinning: panel.scanning
                    onClicked: panel.rescan()
                }
                Toggle {
                    theme: panel.theme
                    on: panel.wifiOn
                    onToggled: {
                        powerProc.command = ["nmcli", "radio", "wifi", panel.wifiOn ? "off" : "on"]
                        powerProc.running = true
                        panel.powerChanged(!panel.wifiOn)
                    }
                }
            }

            Text {
                visible: panel.ethernet
                Layout.fillWidth: true
                text: "\uDB80\uDE00  Ethernet connected"
                color: panel.theme.fg; font.family: panel.theme.font; font.pixelSize: panel.theme.size
            }

            Text {
                visible: !panel.wifiOn || netModel.count === 0
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: panel.wifiOn ? "No networks found" : "Wi-Fi is off"
                color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size
            }

            ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(260, netModel.count * 36)
                visible: panel.wifiOn && netModel.count > 0 && panel.sharing === ""
                clip: true
                model: netModel
                delegate: Rectangle {
                    id: row
                    required property string ssid
                    required property int strength
                    required property string security
                    required property bool active
                    width: ListView.view.width; height: 34
                    color: Qt.rgba(1, 1, 1, ma.pressed ? 0.12 : (ma.containsMouse ? 0.08 : (row.active ? 0.05 : 0)))
                    Behavior on color { ColorAnimation { duration: 90 } }
                    Rectangle { visible: row.active; width: 2; height: parent.height; color: panel.theme.icon }      // the one in use
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                        WifiIcon { level: row.strength >= 75 ? 4 : (row.strength >= 50 ? 3 : (row.strength >= 25 ? 2 : 1)); color: row.active ? panel.theme.icon : panel.theme.fg }
                        Text { Layout.fillWidth: true; text: row.ssid; elide: Text.ElideRight; color: row.active ? panel.theme.icon : panel.theme.fg; font.family: panel.theme.font; font.pixelSize: panel.theme.size }
                        Text { visible: row.security !== "" && row.security !== "--"; text: "\uf023"; color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                        Text { text: row.strength + "%"; color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                        Item { visible: row.active; implicitWidth: 20; implicitHeight: 20 }
                    }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: panel.pick({ ssid: row.ssid, security: row.security, active: row.active }) }
                    MouseArea {                                    // the QR code of the network you are on
                        id: qrArea
                        visible: row.active
                        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                        width: 36; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { panel.sharing = row.ssid; qr.show(row.ssid) }
                        Text { anchors.centerIn: parent; text: "\uf029"; color: qrArea.containsMouse ? panel.theme.bright : panel.theme.icon; font.family: panel.theme.font; font.pixelSize: panel.theme.size }
                    }
                }
            }

            WifiQr { id: qr; visible: panel.sharing !== ""; Layout.fillWidth: true; theme: panel.theme }
            UiButton { visible: panel.sharing !== ""; Layout.alignment: Qt.AlignHCenter; theme: panel.theme; kind: "ghost"; text: "Back"; onClicked: { panel.sharing = ""; qr.clear() } }

            // Password input
            Rectangle {
                visible: panel.selected !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                color: Qt.rgba(1, 1, 1, 0.06)
                border.color: panel.theme.icon; border.width: 1
                TextInput {
                    id: pw
                    anchors.fill: parent; anchors.margins: 10
                    echoMode: TextInput.Password
                    color: panel.theme.fg; clip: true
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: panel.theme.font; font.pixelSize: panel.theme.size
                    onAccepted: panel.connectTo(panel.selected, text)
                    Text {
                        visible: pw.text === ""
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        text: panel.selected + " password (Enter)"
                        color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                visible: panel.status !== ""
                Layout.fillWidth: true
                text: panel.status; wrapMode: Text.Wrap
                color: panel.status.startsWith("Error") ? panel.theme.red : panel.theme.icon
                font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1
            }
        }
    }
}
