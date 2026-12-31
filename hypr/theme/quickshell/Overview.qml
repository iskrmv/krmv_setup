// Overview.qml - SUPER + Tab (or four fingers up): every workspace with its windows, as small live pictures.
// Click a window or a workspace to go there, drag a window to another workspace to move it, middle click closes it.
// Keys: arrows + Enter, 1 ... 0, Escape. The last, empty workspace is a new one.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: ov
    required property var theme
    property bool open: false
    property var clients: []
    property int sel: 1                          // the workspace marked with the keys

    readonly property var monitor: Hyprland.focusedMonitor
    readonly property int current: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    readonly property var spaces: {
        const s = {}
        for (const c of clients) s[c.workspace.id] = true
        s[current] = true
        const ids = Object.keys(s).map(Number).filter(n => n > 0).sort((a, b) => a - b)
        let free = 1
        while (ids.indexOf(free) >= 0) free++
        if (free <= 10) ids.push(free)
        return ids.sort((a, b) => a - b)
    }

    function toggle() { if (open) open = false; else { loadProc.opening = true; loadProc.running = false; loadProc.running = true } }
    function hypr(what) { runProc.queue = runProc.queue.concat([what]); if (!runProc.running) runProc.next() }
    function valid(a) { return /^0x[0-9a-f]+$/.test(a) }
    function go(id) { open = false; hypr("hl.dsp.focus({ workspace = " + id + " })") }
    function focusWindow(a) { if (valid(a)) { open = false; hypr("hl.dsp.focus({ window = \"address:" + a + "\" })") } }
    function closeWindow(a) { if (valid(a)) hypr("hl.dsp.window.close({ window = \"address:" + a + "\" })") }
    function moveWindow(a, id) { if (valid(a)) hypr("hl.dsp.window.move({ workspace = " + id + ", window = \"address:" + a + "\", follow = false })") }
    function step(d) { const i = spaces.indexOf(sel); sel = spaces[Math.max(0, Math.min(spaces.length - 1, i + d))] }

    Process {
        id: runProc
        property var queue: []
        function next() { if (queue.length === 0) return; command = ["hyprctl", "dispatch", queue[0]]; queue = queue.slice(1); running = true }
        onExited: { settle.restart(); next() }
    }
    Timer { id: settle; interval: 90; onTriggered: if (ov.open) loadProc.running = true }
    Process {
        id: loadProc
        property bool opening: false
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let l = []
                try { l = JSON.parse(text) } catch (e) {}
                ov.clients = l.filter(c => c.mapped === true && c.workspace && c.workspace.id > 0 && c.size[0] > 0)
                if (loadProc.opening) { loadProc.opening = false; ov.sel = ov.current; ov.open = true }
            }
        }
    }
    Connections {                                                      // windows that open, close or move meanwhile
        target: Hyprland
        enabled: ov.open
        function onRawEvent(event) { if (/^(openwindow|closewindow|movewindowv2|changefloatingmode)$/.test(event.name)) settle.restart() }
    }
    IpcHandler {
        target: "overview"
        function toggle(): void { ov.toggle() }
    }

    PanelWindow {
        id: win
        screen: { const f = Hyprland.focusedMonitor; return Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0] }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "krmv-ui"
        WlrLayershell.keyboardFocus: ov.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        visible: rev.alive
        Reveal { id: rev; theme: ov.theme; open: ov.open; from: 0.96 }

        Rectangle { anchors.fill: parent; color: Qt.alpha(ov.theme.bg, 0.86); opacity: rev.v }
        MouseArea { anchors.fill: parent; onClicked: ov.open = false }

        Item {
            id: stage
            anchors.fill: parent
            focus: true
            opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape || e.key === Qt.Key_Tab) ov.open = false
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) ov.go(ov.sel)
                else if (e.key === Qt.Key_Left) ov.step(-1)
                else if (e.key === Qt.Key_Right) ov.step(1)
                else if (e.key === Qt.Key_Up) ov.step(-stage.cols)
                else if (e.key === Qt.Key_Down) ov.step(stage.cols)
                else if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) ov.go(e.key === Qt.Key_0 ? 10 : e.key - Qt.Key_0)
                else return
                e.accepted = true
            }

            // ---- the grid: as big as it can be, every cell in the shape of the screen
            readonly property int count: ov.spaces.length
            readonly property real gap: 22
            readonly property real head: 30
            readonly property real shape: win.width / Math.max(1, win.height)
            readonly property int cols: {
                let best = 1, width = 0
                for (let c = 1; c <= count; c++) {
                    const w = cellFor(c)
                    if (w > width + 0.5) { width = w; best = c }
                }
                return best
            }
            function cellFor(c) {
                const r = Math.ceil(count / c)
                return Math.min((stage.width - 120 - gap * (c - 1)) / c, ((stage.height - 120 - gap * (r - 1)) / r - head) * shape, 720)
            }
            readonly property real cw: Math.floor(cellFor(cols))
            readonly property real ch: Math.floor(cw / shape)
            readonly property int rows: Math.ceil(count / cols)
            readonly property real x0: Math.round((width - cols * cw - (cols - 1) * gap) / 2)
            readonly property real y0: Math.round((height - rows * (ch + head) - (rows - 1) * gap) / 2)
            function cellX(i) { return x0 + (i % cols) * (cw + gap) }
            function cellY(i) { return y0 + Math.floor(i / cols) * (ch + head + gap) + head }
            function cellAt(x, y) {
                for (let i = 0; i < count; i++) if (x >= cellX(i) && x < cellX(i) + cw && y >= cellY(i) - head && y < cellY(i) + ch) return i
                return -1
            }
            property int dropOn: -1              // the workspace under the window that is being dragged

            Repeater {
                model: ov.spaces
                delegate: Item {
                    id: cell
                    required property int modelData
                    required property int index
                    readonly property bool marked: modelData === ov.sel
                    readonly property bool fresh: !ov.clients.some(c => c.workspace.id === modelData)
                    x: stage.cellX(index); y: stage.cellY(index) - stage.head; width: stage.cw; height: stage.ch + stage.head
                    Text {
                        height: stage.head; verticalAlignment: Text.AlignVCenter
                        text: cell.fresh && cell.modelData !== ov.current ? cell.modelData + "   New" : String(cell.modelData)
                        color: cell.modelData === ov.current ? ov.theme.icon : (cell.fresh ? ov.theme.dim : ov.theme.bright); font.bold: true
                        font.family: ov.theme.font; font.pixelSize: ov.theme.size
                    }
                    Rectangle {
                        y: stage.head; width: parent.width; height: stage.ch
                        color: stage.dropOn === cell.index ? Qt.alpha(ov.theme.icon, 0.14) : Qt.rgba(1, 1, 1, area.containsMouse ? 0.07 : 0.04)
                        border.width: cell.marked || stage.dropOn === cell.index ? 2 : 1
                        border.color: cell.marked || stage.dropOn === cell.index ? ov.theme.icon : Qt.rgba(1, 1, 1, 0.12)
                        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: ov.go(cell.modelData) }
                    }
                }
            }

            Repeater {
                model: ScriptModel { values: ov.clients.slice().sort((a, b) => (a.floating ? 1 : 0) - (b.floating ? 1 : 0)); objectProp: "address" }
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    // the numbers of the newest list: the object above stays the one from the first time
                    readonly property var c: ov.clients.find(k => k.address === modelData.address) || modelData
                    readonly property int slot: ov.spaces.indexOf(c.workspace.id)
                    readonly property var mon: Hyprland.monitors.values.find(m => m.id === c.monitor) || ov.monitor
                    readonly property real mw: mon ? mon.width / mon.scale : win.width
                    readonly property real k: stage.cw / (mon && mon.lastIpcObject && mon.lastIpcObject.transform % 2 === 1 ? mon.height / mon.scale : mw)
                    readonly property real homeX: stage.cellX(Math.max(0, slot)) + Math.max(0, Math.min(stage.cw - width, (c.at[0] - (mon ? mon.x : 0)) * k))
                    readonly property real homeY: stage.cellY(Math.max(0, slot)) + Math.max(0, Math.min(stage.ch - height, (c.at[1] - (mon ? mon.y : 0)) * k))
                    readonly property var toplevel: { const t = Hyprland.toplevels.values.find(t => "0x" + t.address === modelData.address); return t ? t.wayland : null }
                    readonly property var entry: DesktopEntries.heuristicLookup(modelData.class)
                    property bool held: false
                    property real dx: 0
                    property real dy: 0
                    visible: slot >= 0
                    x: Math.round(homeX + dx); y: Math.round(homeY + dy)
                    width: Math.round(Math.max(24, Math.min(stage.cw, c.size[0] * k) - 2)); height: Math.round(Math.max(18, Math.min(stage.ch, c.size[1] * k) - 2))
                    z: held ? 100 : (c.floating ? 2 : 1)
                    scale: held ? 0.92 : 1
                    opacity: held ? 0.9 : 1
                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    Behavior on x { enabled: !tile.held && rev.v === 1 && ov.theme.motion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !tile.held && rev.v === 1 && ov.theme.motion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    color: ov.theme.bg
                    border.width: 1
                    border.color: mouse.containsMouse || held ? ov.theme.icon : ov.theme.muted
                    clip: true

                    ScreencopyView {
                        id: view
                        anchors { fill: parent; margins: 1 }
                        captureSource: ov.open ? tile.toplevel : null
                        live: true
                    }
                    Column {                                                 // until there is a picture: the icon and the name
                        anchors.centerIn: parent
                        visible: !view.hasContent
                        spacing: 8
                        width: parent.width - 12
                        AppIcon { anchors.horizontalCenter: parent.horizontalCenter; theme: ov.theme
                                  icon: tile.entry && tile.entry.icon ? tile.entry.icon : tile.c.class.toLowerCase()
                                  size: Math.max(16, Math.min(44, tile.height * 0.34)) }
                        Text { visible: tile.height > 90; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                               text: tile.entry ? tile.entry.name : tile.c.class; textFormat: Text.PlainText; color: ov.theme.fg; font.family: ov.theme.font; font.pixelSize: ov.theme.size - 2 }
                    }
                    Rectangle {                                              // the title, under the pointer
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                        height: 24; visible: mouse.containsMouse && !tile.held && tile.height > 60
                        color: Qt.alpha(ov.theme.bg, 0.9)
                        Text { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                               text: tile.c.title || tile.c.class; textFormat: Text.PlainText; color: ov.theme.bright; font.family: ov.theme.font; font.pixelSize: ov.theme.size - 3 }
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: tile.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property point from
                        onPressed: m => from = mapToItem(stage, m.x, m.y)
                        onPositionChanged: m => {
                            if (!(pressedButtons & Qt.LeftButton)) return
                            const p = mapToItem(stage, m.x, m.y)
                            if (!tile.held && Math.hypot(p.x - from.x, p.y - from.y) < 8) return
                            tile.held = true
                            tile.dx = p.x - from.x; tile.dy = p.y - from.y
                            const i = stage.cellAt(p.x, p.y)
                            stage.dropOn = i === tile.slot ? -1 : i
                        }
                        onReleased: m => {
                            if (!tile.held) { if (m.button === Qt.MiddleButton) ov.closeWindow(tile.modelData.address); else ov.focusWindow(tile.modelData.address); return }
                            const to = stage.dropOn
                            tile.held = false; stage.dropOn = -1
                            tile.dx = 0; tile.dy = 0
                            if (to >= 0) {
                                const id = ov.spaces[to], a = tile.modelData.address
                                ov.clients = ov.clients.map(k => k.address === a ? Object.assign({}, k, { workspace: { id: id, name: String(id) } }) : k)      // at once; Hyprland's answer follows
                                ov.moveWindow(a, id)
                            }
                        }
                        onCanceled: { tile.held = false; stage.dropOn = -1; tile.dx = 0; tile.dy = 0 }
                    }
                }
            }
        }
    }
}
