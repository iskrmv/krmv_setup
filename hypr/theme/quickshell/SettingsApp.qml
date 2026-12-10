// SettingsApp.qml - the Settings app (SUPER + I). A sidebar with pages; every page is made of cards with plain-language rows.
// It only draws: reading and changing things is done by scripts/settings-api.sh (see that file).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: app
    required property var theme
    property var widgets: []                       // [{ id, name, enabled }] from shell.qml
    signal closeRequested()
    property var widgetOpts: ({})
    signal optionChanged(string key, var value)
    signal widgetToggled(string id, bool on)
    signal moveWidgetsRequested()

    readonly property string api: Quickshell.env("HOME") + "/.config/hypr/scripts/settings-api.sh"
    property int page: 0
    property var st: ({ night: false, mouse: false, polkitClassic: false, batteryWarn: true, animations: { preset: "sharp", window: "auto", workspace: "auto" }, phone: { auto: true, mounted: false, tool: true, dir: "~/Phone" }, stretch: { enabled: false, width: 1440, height: 1080 },
                        layouts: "", screenMode: "extend", screens: 1, appearance: { font: "JetBrainsMono Nerd Font", termFont: "JetBrainsMono Nerd Font", cursor: "default", cursorSize: 24, palette: "tokyo-night", accent: "", transparency: true, glass: "subtle", blur: true }, dnsOn: false, dnsHost: "", locState: "on", plug: { enabled: true, power: true, usb: true, style: "classic", volume: 70, themeOk: true, customOk: false }, netMerge: { installed: false, running: false }, input: { mouseSens: 0, mouseAccel: "adaptive", mouseNatural: false, mouseScroll: 1, leftHanded: false, tpNatural: true, tpTap: true, tpDwt: true, tpScroll: 0.5 }, monitors: [], geo: [], wifi: [], sinks: [], defaultSink: "", dns: "" })
    signal touchpadNaturalChanged(bool on)         // the touchpad's natural scrolling was switched: the bar's volume / brightness follow it
    signal appearanceChanged(var cfg)              // fonts, colours or glass changed: shell.qml applies them to the bar and the panels at once
    Palettes { id: pal }
    property bool applyPending: false              // an appearance setting was changed: tell the shell when the queue is done
    function applyAppearance() { callApi(["appearance", "get"], t => app.appearanceChanged(parse(t, {}))) }
    property var cursors: []                       // installed cursor themes (loaded when the Appearance page opens)
    property string fontMsg: ""
    property bool hasBattery: true                 // set by shell.qml: a laptop has a battery, a desktop PC does not
    property string lastState: ""                  // the last state text: the page is only redrawn when something really changed
    property string dnsBusy: ""                    // the host being switched to ("stop" = turning it off), "" = nothing going on
    property int dnsSecs: 0
    property string dnsMsg: ""
    property bool dnsOk: true
    property bool dnsWarn: false
    property var pending: null                     // a display change waiting for "Keep / Revert": { name, oldRec, newRec }
    property int pendingLeft: 0
    property string confirmForget: ""

    // data that is loaded when its page opens (kept apart from the quick "state")
    property var camera: ({ present: false, blocked: false, inUse: [], portal: [] })
    property var wifiList: []
    property bool scanning: false
    property string joinSsid: ""                   // the network whose password field is open
    property string joinMsg: ""
    property bool joining: false
    property var appRoles: []
    property var mimes: []
    property var binds: []
    property var fixedBinds: []
    property string captureId: ""                  // the shortcut that is waiting for new keys
    property string bindMsg: ""              // uuid of the Wi-Fi network that asks "really forget?"

    readonly property var pages: [
        { name: "Display",  icon: "\uf108", desc: "Resolution, size of everything, rotation and stretched games." },
        { name: "Appearance", icon: "\uf1fc", desc: "Fonts and the mouse cursor." },
        { name: "Network",  icon: "\uf1eb", desc: "Wi-Fi networks you know, private DNS and net-merge." },
        { name: "Sound",    icon: "\uf028", desc: "Where the sound goes, plug sounds and how loud your laptop can be." },
        { name: "Input",    icon: "\uf245", desc: "Mouse, touchpad and keyboard layouts." },
        { name: "Widgets",  icon: "\uf009", desc: "What lives on your desktop and in the top bar." },
        { name: "Privacy",  icon: "\uf124", desc: "Camera and location: who may use them." },
        { name: "Apps",     icon: "\uf00a", desc: "Which app opens what." },
        { name: "Shortcuts", icon: "\uf11c", desc: "Every keyboard shortcut. Click Change, then press the new keys." },
        { name: "System",   icon: "\uf013", desc: "Night mode, the password dialog and tidying up." }
    ]

    screen: Quickshell.screens[0]
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"

    onVisibleChanged: if (visible) { refresh(); fade.restart(); pageEntered() }
    onPageChanged: { fade.restart(); flick.contentY = 0; pageEntered() }
    function pageEntered() {
        refresh()
        if (page !== 2 && dnsBusy === "") dnsMsg = ""
        if (page === 1) loadCursors()
        if (page === 2 && wifiList.length === 0) scanWifi()
        if (page === 6) loadCamera()
        if (page === 7 && appRoles.length === 0) loadApps()
        if (page === 8) loadBinds()
    }
    // every page slides in a little and fades in
    ParallelAnimation {
        id: fade
        NumberAnimation { target: pageCol; property: "opacity"; from: 0; to: 1; duration: 170 }
        NumberAnimation { target: pageCol; property: "y"; from: 44; to: 28; duration: 190; easing.type: Easing.OutCubic }
    }

    // ---- talking to the backend ----
    // The state is asked for the open page only (the Widgets, Apps and Shortcuts pages have nothing to poll): reading everything
    // every few seconds started about a hundred programs and made the window stutter. The answer is merged into what is known.
    function refresh() {
        if (stateProc.running || page === 5 || page === 7 || page === 8) return
        stateProc.askedPage = page
        stateProc.command = ["sh", app.api, "state", String(page)]
        stateProc.running = true
    }
    Process {
        id: stateProc
        property int askedPage: 0
        command: ["sh", app.api, "state", "0"]
        onExited: if (stateProc.askedPage !== app.page) app.refresh()         // the page changed while it was reading
        stdout: StdioCollector {
            onStreamFinished: {
                const key = stateProc.askedPage + ":" + text
                if (key === app.lastState) return                              // nothing changed: nothing to redraw
                try { app.st = Object.assign({}, app.st, JSON.parse(text)); app.lastState = key } catch (e) { console.warn("Settings state: " + e) }
            }
        }
    }
    // calls that answer with text (JSON): callApi(["apps", "list"], text => ...)
    property var callQueue: []
    property var callCur: null
    function callApi(args, cb) { callQueue = callQueue.concat([{ args: args, cb: cb }]); if (!callProc.running && !advance.running) nextCall() }
    function nextCall() {
        if (callQueue.length === 0) return
        callCur = callQueue[0]; callQueue = callQueue.slice(1)
        callProc.command = ["sh", app.api].concat(callCur.args)
        callProc.running = true
    }
    Process {
        id: callProc
        stdout: StdioCollector {
            onStreamFinished: {
                const c = app.callCur; app.callCur = null
                try { if (c && c.cb) c.cb(text) } catch (e) { console.warn("Settings call: " + e) }
                advance.restart()
            }
        }
    }
    Timer { id: advance; interval: 40; onTriggered: { if (callProc.running) advance.restart(); else app.nextCall() } }
    // Private DNS can take up to ~30 s (it checks the server and restarts the network): it runs on its own, with a progress bar
    function setDns(target) {
        if (dnsBusy !== "") return
        dnsBusy = target; dnsMsg = ""; dnsSecs = 0
        dnsProc.command = ["sh", app.api, "dns", target]
        dnsProc.running = true
    }
    Process {
        id: dnsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const r = app.parse(text, { ok: false, msg: "The DNS tool gave no answer." })
                app.dnsOk = r.ok === true
                app.dnsWarn = r.ok === true && !!r.warn
                app.dnsMsg = (r.ok === true && r.warn) ? r.warn : (r.msg || "")
                app.dnsBusy = ""
                app.lastState = ""
                app.refresh()
            }
        }
    }
    Timer { interval: 1000; running: app.dnsBusy !== ""; repeat: true; onTriggered: app.dnsSecs += 1 }
    // Lists (fonts, keyboard layouts) are chosen in the picker inside this window: a search box and a list, names that START with
    // the typed letters first. (rofi is only used for the launcher, the emoji picker and the shortcut list.)
    property string pickKind: ""
    function pickFont(kind) {
        pickKind = kind
        callApi(["appearance", "fonts", kind], t => {
            const names = parse(t, [])
            picker.open(kind === "terminal" ? "Terminal font" : "Desktop font",
                        names.map(n => ({ label: n, value: n, family: n })),
                        { fontPreview: true, hint: kind === "terminal" ? "Only fixed-width fonts are listed. Every name is shown in its own font." : "Every name is shown in its own font." })
        })
    }
    function pickLayout() {
        pickKind = "layout"
        callApi(["layout", "available"], t => {
            const names = parse(t, [])
            picker.open("Add a keyboard layout", names.map(n => ({ label: n, value: n })), { hint: "us, ru, de, fr, uz, tr ..." })
        })
    }
    function picked(value) {
        if (pickKind === "layout") { act(["layout", "add", value]); return }
        if (pickKind.indexOf("role:") === 0) { act(["apps", "set", pickKind.substring(5), value]); reloadApps.restart(); return }
        if (pickKind.indexOf("mime:") === 0) { act(["mime", "set", pickKind.substring(5), value]); mimeRefresh.restart(); return }
        act(["appearance", "set", pickKind === "terminal" ? "term_font" : "font", value])
        fontMsg = "Font changed to " + value + "."
    }
    function loadCursors() { callApi(["appearance", "cursors"], t => { app.cursors = parse(t, []) }) }
    function parse(text, fallback) { try { return JSON.parse(text) } catch (e) { return fallback } }

    function loadCamera() { callApi(["camera", "state"], t => { app.camera = parse(t, app.camera) }) }
    function scanWifi() { scanning = true; callApi(["wifi", "scan"], t => { app.wifiList = parse(t, []); app.scanning = false }) }
    function joinWifi(ssid, pass) {
        joining = true; joinMsg = ""
        callApi(["wifi", "join", ssid, pass], t => {
            const r = parse(t, { ok: false, msg: "No answer from the network service." })
            app.joining = false
            if (r.ok) { app.joinSsid = ""; app.joinMsg = ""; app.scanWifi(); app.refresh() }
            else { app.joinMsg = r.msg; app.joinSsid = ssid }
        })
    }
    function loadApps() { callApi(["apps", "list"], t => { app.appRoles = parse(t, []) }) }
    // File types: the search asks the backend (by extension or by name: docx, pdf, image/png); the results are listed below the box
    property var mimeResults: []
    function searchMimes(text) {
        if (text.trim() === "") { mimeResults = []; return }
        callApi(["mime", "find", text.trim()], t => { app.mimeResults = parse(t, []) })
    }
    function appItems(cands) {                      // the apps that say they can open it first, then every other app
        return cands.map(c => ({ label: c.name + (c.other ? "   (other app)" : ""), value: c.file }))
    }
    function pickApp(role) {
        pickKind = "role:" + role.id
        picker.open("Default for: " + role.label, appItems(role.candidates),
                    { hint: "Apps that can open this kind of file are first. \"(other app)\" ones do not list it, but you can still choose them." })
    }
    function pickMime(mime) {
        pickKind = "mime:" + mime
        callApi(["mime", "candidates", mime], t => {
            picker.open("Default for: " + mime, appItems(parse(t, [])),
                        { hint: "Apps that can open this kind of file are first. \"(other app)\" ones do not list it, but you can still choose them." })
        })
    }
    function loadBinds() {
        callApi(["binds", "list"], t => { app.binds = parse(t, []) })
        callApi(["binds", "fixed"], t => { app.fixedBinds = parse(t, []) })
    }
    // a key press -> "SUPER + SHIFT + T"
    function comboFromEvent(e) {
        const k = e.key
        if (k === Qt.Key_Shift || k === Qt.Key_Control || k === Qt.Key_Alt || k === Qt.Key_Meta || k === Qt.Key_AltGr
            || k === Qt.Key_Super_L || k === Qt.Key_Super_R) return ""
        let name = ""
        if (k >= Qt.Key_A && k <= Qt.Key_Z) name = String.fromCharCode(k)
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) name = String.fromCharCode(k)
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) name = "F" + (k - Qt.Key_F1 + 1)
        else {
            const map = {}
            map[Qt.Key_Return] = "Return"; map[Qt.Key_Enter] = "Return"; map[Qt.Key_Tab] = "Tab"; map[Qt.Key_Backtab] = "Tab"
            map[Qt.Key_Space] = "space"; map[Qt.Key_BackSpace] = "BackSpace"; map[Qt.Key_Delete] = "Delete"
            map[Qt.Key_Home] = "Home"; map[Qt.Key_End] = "End"; map[Qt.Key_Left] = "Left"; map[Qt.Key_Right] = "Right"
            map[Qt.Key_Up] = "Up"; map[Qt.Key_Down] = "Down"; map[Qt.Key_PageUp] = "Prior"; map[Qt.Key_PageDown] = "Next"
            map[Qt.Key_Print] = "Print"; map[Qt.Key_Comma] = "comma"; map[Qt.Key_Period] = "period"; map[Qt.Key_Slash] = "slash"
            map[Qt.Key_Semicolon] = "semicolon"; map[Qt.Key_Minus] = "minus"; map[Qt.Key_Equal] = "equal"
            map[Qt.Key_BracketLeft] = "bracketleft"; map[Qt.Key_BracketRight] = "bracketright"
            map[Qt.Key_QuoteLeft] = "grave"; map[Qt.Key_Backslash] = "backslash"; map[Qt.Key_Apostrophe] = "apostrophe"
            name = map[k] || ""
        }
        if (name === "") return ""
        let c = ""
        if (e.modifiers & Qt.MetaModifier) c += "SUPER + "
        if (e.modifiers & Qt.ControlModifier) c += "CTRL + "
        if (e.modifiers & Qt.AltModifier) c += "ALT + "
        if ((e.modifiers & Qt.ShiftModifier) || k === Qt.Key_Backtab) c += "SHIFT + "
        return c + name
    }
    function setBind(id, combo) {
        captureId = ""
        callApi(["binds", "set", id, combo], t => {
            const s = t.trim()
            app.bindMsg = s.startsWith("ok ") ? "Saved: " + s.substring(3) : s.replace(/^error\s*/, "")
            app.loadBinds()
        })
    }

    property var queue: []
    function act(args) {
        if (args[0] === "appearance" && (args[1] === "set" || args[1] === "reset")) applyPending = true
        if (args[0] === "open") closeRequested()     // menus opened from here need the keyboard, so this window gets out of the way
        queue = queue.concat([args]); if (!actProc.running) runNext() }
    function runNext() {
        if (queue.length === 0) {
            if (applyPending) { applyPending = false; applyAppearance() }
            refresh(); if (page === 6) loadCamera(); return
        }
        const a = queue[0]; queue = queue.slice(1)
        actProc.command = ["sh", app.api].concat(a)
        actProc.running = true
    }
    Process { id: actProc; onExited: app.runNext() }
    Timer { interval: 4000; running: app.visible; repeat: true
            onTriggered: { if (!actProc.running) app.refresh(); if (app.page === 6) app.loadCamera() } }

    // ---- display changes: apply, then 12 seconds to keep or revert ----
    function recOf(m, mode, scale, transform) {
        return [m.name, mode, m.x + "x" + m.y, String(scale), String(transform), ""].join("\t")
    }
    function currentMode(m) { return m.width + "x" + m.height + "@" + m.rate }
    function sameMode(m, modeStr) {
        const p = modeStr.split("@")
        return p[0] === (m.width + "x" + m.height) && Math.abs(parseFloat(p[1]) - m.rate) < 0.6
    }
    function changeDisplay(m, mode, scale, transform) {
        if (pending) return
        const oldRec = recOf(m, currentMode(m), m.scale, m.transform)
        const newRec = recOf(m, mode, scale, transform)
        pending = { name: m.name, oldRec: oldRec, newRec: newRec }
        pendingLeft = 12
        act(["display", "live", newRec])
    }
    function keepDisplay() { if (!pending) return; act(["display", "save", pending.newRec]); pending = null }
    function revertDisplay() { if (!pending) return; act(["display", "live", pending.oldRec]); pending = null }
    Timer { interval: 1000; running: app.pending !== null; repeat: true
        onTriggered: { app.pendingLeft -= 1; if (app.pendingLeft <= 0) app.revertDisplay() } }

    // pointer speed: send the value shortly after you stop dragging
    property real pendingSens: 0
    Timer { id: sensTimer; interval: 160; onTriggered: app.act(["input", "set", "mouse_sens", String(app.pendingSens)]) }

    // ---- window ----
    Shortcut { sequence: "Escape"; enabled: app.captureId === ""; onActivated: app.closeRequested() }
    // while a shortcut waits for new keys, this item receives every key press
    Item {
        id: keyCatcher
        focus: app.captureId !== ""
        Keys.onPressed: event => {
            event.accepted = true
            if (event.key === Qt.Key_Escape) { app.captureId = ""; app.bindMsg = ""; return }
            const combo = app.comboFromEvent(event)
            if (combo !== "") app.setBind(app.captureId, combo)
        }
    }
    onCaptureIdChanged: if (captureId !== "") keyCatcher.forceActiveFocus()
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); MouseArea { anchors.fill: parent; onClicked: app.closeRequested() } }

    Rectangle {
        id: win
        anchors.centerIn: parent
        opacity: app.visible ? 1 : 0
        scale: app.visible ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        width: Math.min(app.width - 80, 1040); height: Math.min(app.height - 80, 700)
        color: app.theme.surface
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        MouseArea { anchors.fill: parent }      // clicks inside never close the window

        // ===== sidebar =====
        Rectangle {
            id: side
            width: 220
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            color: Qt.rgba(0, 0, 0, 0.22)
            ColumnLayout {
                anchors { fill: parent; margins: 14 }
                spacing: 4
                RowLayout {
                    Layout.leftMargin: 6; Layout.topMargin: 4; Layout.bottomMargin: 18
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; color: app.theme.icon
                        Text { anchors.centerIn: parent; text: "\uf013"; color: app.theme.bg
                               font.family: app.theme.font; font.pixelSize: app.theme.size + 6 }
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "Settings"; color: app.theme.bright; font.bold: true
                               font.family: app.theme.font; font.pixelSize: app.theme.size + 4 }
                        Text { text: "krmv-setup"; color: app.theme.dim
                               font.family: app.theme.font; font.pixelSize: app.theme.size - 3 }
                    }
                }
                Repeater {
                    model: app.pages
                    delegate: Rectangle {
                        id: item
                        required property var modelData
                        required property int index
                        readonly property bool sel: app.page === index
                        Layout.fillWidth: true; Layout.preferredHeight: 40
                        color: sel ? Qt.rgba(1, 1, 1, 0.07) : (hov.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                        Rectangle { width: 3; height: parent.height; color: app.theme.icon; visible: item.sel }
                        Row {
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            spacing: 14
                            Text { width: 20; horizontalAlignment: Text.AlignHCenter; text: item.modelData.icon
                                   color: item.sel ? app.theme.icon : app.theme.dim
                                   font.family: app.theme.font; font.pixelSize: app.theme.size + 1 }
                            Text { text: item.modelData.name; color: item.sel ? app.theme.bright : app.theme.fg; font.bold: item.sel
                                   font.family: app.theme.font; font.pixelSize: app.theme.size }
                        }
                        MouseArea { id: hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.page = item.index }
                    }
                }
                Item { Layout.fillHeight: true }
                Text {
                    Layout.leftMargin: 8
                    text: "Esc closes"; color: app.theme.dim
                    font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                }
            }
        }

        // ===== page =====
        Flickable {
            id: flick
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            contentWidth: width
            contentHeight: pageCol.implicitHeight + 64
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: pageCol
                x: 32; y: 28
                width: flick.width - 64
                spacing: 16

                ColumnLayout {
                    spacing: 4
                    Layout.bottomMargin: 6
                    Text {
                        text: app.pages[app.page].name
                        color: app.theme.bright; font.bold: true
                        font.family: app.theme.font; font.pixelSize: app.theme.size + 12
                    }
                    Text {
                        text: app.pages[app.page].desc
                        color: app.theme.dim
                        font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                    }
                }

                // =================================================== DISPLAY
                ColumnLayout {
                    visible: app.page === 0
                    Layout.fillWidth: true; spacing: 16

                    // Screen mode: what the Fn display key does (the same four choices, like Windows + P)
                    UiCard {
                        visible: app.st.screens >= 2
                        theme: app.theme
                        icon: "\uf108"; title: "Screen mode"
                        subtitle: "What to show on your screens. The Fn display key (and SUPER + P) goes through these four in turn; change that shortcut in Keyboard shortcuts."
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: [ { id: "internal", name: "Laptop screen only" }, { id: "mirror", name: "Duplicate" },
                                         { id: "extend", name: "Extend" }, { id: "external", name: "Other screen only" } ]
                                delegate: UiButton {
                                    required property var modelData
                                    theme: app.theme; text: modelData.name
                                    kind: app.st.screenMode === modelData.id ? "primary" : "secondary"
                                    onClicked: app.act(["displaymode", modelData.id])
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.st.screenMode === "mirror" ? "Duplicate: the same picture on every screen."
                                  : app.st.screenMode === "internal" ? "Only the laptop screen is on; the other screens are switched off."
                                  : app.st.screenMode === "external" ? "Only the other screen is on; the laptop screen is switched off (after a restart it is back on)."
                                  : "Extend: every screen shows its own part of the desktop."
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }

                    // keep / revert bar
                    Rectangle {
                        visible: app.pending !== null
                        Layout.fillWidth: true; implicitHeight: 54
                        color: Qt.rgba(0.88, 0.69, 0.41, 0.12)
                        border.width: 1; border.color: "#e0af68"
                        RowLayout {
                            anchors { fill: parent; leftMargin: 16; rightMargin: 12 }
                            spacing: 10
                            Text { Layout.fillWidth: true; color: app.theme.bright
                                   text: "Keep these display settings?  Going back in " + app.pendingLeft + " s"
                                   font.family: app.theme.font; font.pixelSize: app.theme.size }
                            UiButton { theme: app.theme; text: "Go back"; onClicked: app.revertDisplay() }
                            UiButton { theme: app.theme; text: "Keep"; kind: "primary"; onClicked: app.keepDisplay() }
                        }
                    }

                    Repeater {
                        model: app.st.monitors
                        delegate: UiCard {
                            id: monCard
                            required property var modelData
                            theme: app.theme
                            icon: "\uf108"; title: modelData.name + (modelData.make ? "   " + modelData.make + " " + modelData.model : "")
                            subtitle: modelData.width + " x " + modelData.height + " at " + Math.round(modelData.rate) + " Hz, scale " + modelData.scale

                            RowLayout {
                                Layout.fillWidth: true; spacing: 18
                                Item {   // a drawing of the screen, with the real proportions
                                    readonly property bool turned: monCard.modelData.transform % 2 === 1
                                    readonly property real ratio: turned ? monCard.modelData.width / monCard.modelData.height
                                                                         : monCard.modelData.height / monCard.modelData.width
                                    Layout.preferredWidth: 150; Layout.preferredHeight: 100
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.turned ? Math.min(90, 100 / Math.max(0.1, parent.ratio)) : 144
                                        height: parent.turned ? 100 : Math.min(100, 144 * parent.ratio)
                                        color: Qt.rgba(1, 1, 1, 0.05); border.width: 2; border.color: app.theme.icon
                                        Text { anchors.centerIn: parent; color: app.theme.bright; font.bold: true
                                               text: monCard.modelData.width + "\u00d7" + monCard.modelData.height
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                                    }
                                }
                                ColumnLayout {
                                    spacing: 3
                                    Text { text: Math.round(monCard.modelData.rate) + " Hz"; color: app.theme.bright; font.bold: true
                                           font.family: app.theme.font; font.pixelSize: app.theme.size + 8 }
                                    Text { text: "Scale " + Math.round(monCard.modelData.scale * 100) + "%   \u00b7   rotation " + monCard.modelData.transform * 90 + "\u00b0"
                                           color: app.theme.dim; font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                                }
                            }
                            UiRow {
                                theme: app.theme; title: "Size of everything"; subtitle: "Scale. 100% is sharpest and smallest."
                                UiSegment {
                                    theme: app.theme; current: monCard.modelData.scale
                                    options: [ { label: "100%", value: 1 }, { label: "125%", value: 1.25 }, { label: "150%", value: 1.5 },
                                               { label: "175%", value: 1.75 }, { label: "200%", value: 2 } ]
                                    onPicked: v => app.changeDisplay(monCard.modelData, app.currentMode(monCard.modelData), v, monCard.modelData.transform)
                                }
                            }
                            UiRow {
                                theme: app.theme; title: "Rotation"
                                UiSegment {
                                    theme: app.theme; current: monCard.modelData.transform
                                    options: [ { label: "0\u00b0", value: 0 }, { label: "90\u00b0", value: 1 }, { label: "180\u00b0", value: 2 }, { label: "270\u00b0", value: 3 } ]
                                    onPicked: v => app.changeDisplay(monCard.modelData, app.currentMode(monCard.modelData), monCard.modelData.scale, v)
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 8
                                Text { text: "Resolution and refresh rate"; color: app.theme.bright
                                       font.family: app.theme.font; font.pixelSize: app.theme.size }
                                Flow {
                                    Layout.fillWidth: true; spacing: 6
                                    Repeater {
                                        model: monCard.modelData.modes.slice(0, 18)
                                        delegate: UiButton {
                                            required property string modelData
                                            theme: app.theme
                                            text: modelData.replace(/\.00$/, "").replace("@", " @ ") + " Hz"
                                            kind: app.sameMode(monCard.modelData, modelData) ? "primary" : "secondary"
                                            onClicked: app.changeDisplay(monCard.modelData, modelData, monCard.modelData.scale, monCard.modelData.transform)
                                        }
                                    }
                                }
                                RowLayout {
                                    spacing: 8
                                    UiInput { id: customRes; theme: app.theme; placeholder: "Custom: 1440x1080 or 1440x1080@60"; implicitWidth: 300
                                              onAccepted: customBtn.clicked() }
                                    UiButton {
                                        id: customBtn
                                        theme: app.theme; text: "Use it"
                                        onClicked: {
                                            let v = customRes.text.trim()
                                            if (!/^\d{3,5}x\d{3,5}(@\d+(\.\d+)?)?$/.test(v)) return
                                            if (v.indexOf("@") < 0) v += "@" + Math.round(monCard.modelData.rate)
                                            app.changeDisplay(monCard.modelData, v, monCard.modelData.scale, monCard.modelData.transform)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf186"; title: "Night mode"
                        UiRow {
                            theme: app.theme; title: "Warmer colors in the evening"; subtitle: "Less blue light for your eyes. Applies to the whole screen."
                            Toggle { theme: app.theme; on: app.st.night; onToggled: app.act(["toggle-night"]) }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf0b2"; title: "Stretched resolution for games"
                        subtitle: "Play at 4:3 and stretch it over the whole 16:9 screen. Add  krmv-stretch %command%  to the game's Steam launch options once; this switch then turns it on and off for that game."
                        UiRow {
                            theme: app.theme; title: "Stretch"
                            Toggle { theme: app.theme; on: app.st.stretch.enabled; onToggled: app.act(["stretch", "enabled", app.st.stretch.enabled ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Method"
                            subtitle: app.st.stretch.method === "gamescope"
                                      ? "gamescope: the Steam overlay works, but some games limit the frame rate or capture the mouse differently."
                                      : "Native Wayland (recommended): same as SDL_VIDEO_DRIVER=wayland. Full speed, normal mouse. Pick the 4:3 resolution inside the game. No Steam overlay."
                            UiSegment {
                                theme: app.theme; current: app.st.stretch.method
                                options: [ { label: "Native Wayland", value: "wayland" }, { label: "gamescope", value: "gamescope" } ]
                                onPicked: v => app.act(["stretch", "method", v])
                            }
                        }
                        UiRow {
                            visible: app.st.stretch.method === "gamescope"
                            theme: app.theme; title: "Game resolution"; subtitle: "Only for the gamescope method."
                            UiSegment {
                                theme: app.theme; current: app.st.stretch.width + "x" + app.st.stretch.height
                                options: [ { label: "1024x768", value: "1024x768" }, { label: "1280x960", value: "1280x960" },
                                           { label: "1440x1080", value: "1440x1080" }, { label: "1600x1200", value: "1600x1200" } ]
                                onPicked: v => app.act(["stretch", "size", v])
                            }
                        }
                        UiButton { theme: app.theme; icon: "\uf0c5"; text: "Copy the Steam launch option"; onClicked: app.act(["stretch", "copy"]) }
                    }
                }

                // =================================================== APPEARANCE
                ColumnLayout {
                    visible: app.page === 1
                    Layout.fillWidth: true; spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\uf53f"; title: "Colours"
                        subtitle: "The colours of the bar, panels, popups, Settings and notifications. Pick a scheme, then (if you like) your own accent colour for the icons and highlights."
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: pal.order
                                delegate: UiButton {
                                    required property string modelData
                                    theme: app.theme; text: pal.presets[modelData].name
                                    kind: app.st.appearance.palette === modelData ? "primary" : "secondary"
                                    onClicked: app.act(["appearance", "set", "palette", modelData])
                                }
                            }
                        }
                        Row {                                      // the colours of the chosen scheme
                            spacing: 4
                            Repeater {
                                model: ["bg", "fg", "muted", "purple", "blue", "yellow", "red"]
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 34; height: 14; color: (pal.presets[app.st.appearance.palette] || pal.presets["tokyo-night"])[modelData]
                                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.2)
                                }
                            }
                            Rectangle { width: 34; height: 14; color: app.theme.icon; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.2) }
                        }
                        UiRow {
                            theme: app.theme; title: "Accent colour"
                            subtitle: app.st.appearance.accent !== "" ? app.st.appearance.accent + "   (your colour)" : "The scheme's own"
                            UiButton { theme: app.theme; text: "Scheme's own"; active: app.st.appearance.accent !== ""
                                       onClicked: app.act(["appearance", "set", "accent", "default"]) }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: ["#0db9d7", "#2ac3de", "#7aa2f7", "#ad8ee6", "#f7768e", "#ff9e64", "#e0af68", "#9ece6a", "#73daca", "#f2f2f2"]
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool mine: app.st.appearance.accent.toLowerCase() === modelData
                                    width: 28; height: 28; color: modelData
                                    border.width: mine ? 2 : 1; border.color: mine ? app.theme.bright : Qt.rgba(1, 1, 1, 0.25)
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: app.act(["appearance", "set", "accent", parent.modelData]) }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            UiInput { id: hexIn; theme: app.theme; Layout.fillWidth: true; placeholder: "Your own colour, like #ff8800" }
                            UiButton {
                                theme: app.theme; text: "Use it"; kind: "primary"
                                active: /^#[0-9a-fA-F]{6}$/.test(hexIn.text.trim())
                                onClicked: app.act(["appearance", "set", "accent", hexIn.text.trim()])
                            }
                        }
                        UiButton { theme: app.theme; text: "Back to the default colours and glass"
                                   onClicked: { app.act(["appearance", "reset", "colors"]) } }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf1fc"; title: "Glass"
                        subtitle: "Windows can be a little see-through, with what is behind them blurred. Each one has its own switch."
                        UiRow {
                            theme: app.theme; title: "Transparency"
                            subtitle: app.st.appearance.transparency ? "The windows let a little of what is behind them show." : "Off: the windows are solid."
                            Toggle { theme: app.theme; on: app.st.appearance.transparency
                                     onToggled: app.act(["appearance", "set", "transparency", app.st.appearance.transparency ? "off" : "on"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "How much"
                            opacity: app.st.appearance.transparency ? 1 : 0.4
                            UiSegment {
                                theme: app.theme; current: app.st.appearance.glass
                                options: [ { label: "Subtle", value: "subtle" }, { label: "Light", value: "light" }, { label: "Medium", value: "medium" } ]
                                onPicked: v => app.act(["appearance", "set", "glass", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Blur"
                            subtitle: app.st.appearance.transparency ? "Blurs what is behind the windows (done by Hyprland)." : "Blur is only visible when Transparency is on."
                            Toggle { theme: app.theme; on: app.st.appearance.blur
                                     onToggled: app.act(["appearance", "set", "blur", app.st.appearance.blur ? "off" : "on"]) }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf031"; title: "Fonts"
                        subtitle: "Pick from the fonts installed on this computer. Type to search: names that start with the letters come first."
                        UiRow {
                            theme: app.theme; title: "Desktop font"
                            subtitle: app.st.appearance.font + "   (the bar, panels, Settings, the launcher and the lock screen)"
                            UiButton {
                                theme: app.theme; text: "Change"; onClicked: app.pickFont("desktop")
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Terminal font"
                            subtitle: app.st.appearance.termFont + "   (kitty; only fixed-width fonts are listed)"
                            UiButton {
                                theme: app.theme; text: "Change"; onClicked: app.pickFont("terminal")
                            }
                        }
                        Text {
                            visible: app.fontMsg !== ""
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.fontMsg; color: app.theme.icon
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: "The small icons in the bar come from a Nerd Font. If you pick a font without them, they are taken from your other fonts; if some look wrong, pick a font whose name ends in Nerd Font."
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                        UiButton {
                            theme: app.theme; text: "Back to the default fonts"
                            onClicked: { app.act(["appearance", "reset", "fonts"]); app.applyAppearance(); app.fontMsg = "Default fonts restored." }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf245"; title: "Mouse cursor"
                        subtitle: "The look and the size of the pointer."
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: app.cursors
                                delegate: UiButton {
                                    required property var modelData
                                    theme: app.theme; text: modelData.name
                                    kind: app.st.appearance.cursor === modelData.id ? "primary" : "secondary"
                                    onClicked: app.act(["appearance", "set", "cursor", modelData.id])
                                }
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Size"
                            UiSegment {
                                theme: app.theme; current: app.st.appearance.cursorSize
                                options: [ { label: "Small", value: 24 }, { label: "Medium", value: 32 }, { label: "Large", value: 48 }, { label: "Huge", value: 64 } ]
                                onPicked: v => app.act(["appearance", "set", "cursor_size", String(v)])
                            }
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.cursors.length <= 2 ? "Only the built-in cursor is installed. More: yay -S bibata-cursor-theme-bin (or run the setup installer again). Apps that are already open may keep the old cursor until you restart them."
                                                          : "Apps that are already open may keep the old cursor until you restart them."
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                }

                // =================================================== NETWORK
                ColumnLayout {
                    visible: app.page === 2
                    Layout.fillWidth: true; spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\uf1eb"; title: "Wi-Fi networks you know"
                        subtitle: "Connect, let a network connect by itself, or forget it."
                        Text {
                            visible: app.st.wifi.length === 0
                            text: "No saved Wi-Fi networks yet."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.st.wifi
                            delegate: Rectangle {
                                id: wrow
                                required property var modelData
                                Layout.fillWidth: true; implicitHeight: 50
                                color: Qt.rgba(1, 1, 1, 0.03)
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                    spacing: 10
                                    Text { text: "\uf1eb"; color: wrow.modelData.active ? app.theme.icon : app.theme.dim
                                           font.family: app.theme.font; font.pixelSize: app.theme.size + 2 }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { text: wrow.modelData.name; color: app.theme.bright; elide: Text.ElideRight; Layout.fillWidth: true
                                               font.family: app.theme.font; font.pixelSize: app.theme.size }
                                        Text { text: wrow.modelData.active ? "Connected" : (wrow.modelData.auto ? "Connects by itself" : "Manual")
                                               color: wrow.modelData.active ? app.theme.icon : app.theme.dim
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 3 }
                                    }
                                    Text { text: "Auto"; color: app.theme.dim; font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                                    Toggle { theme: app.theme; on: wrow.modelData.auto
                                             onToggled: app.act(["wifi", "auto", wrow.modelData.uuid, wrow.modelData.auto ? "no" : "yes"]) }
                                    UiButton { theme: app.theme; text: "Connect"; visible: !wrow.modelData.active
                                               onClicked: app.act(["wifi", "connect", wrow.modelData.uuid]) }
                                    UiButton { theme: app.theme; kind: app.confirmForget === wrow.modelData.uuid ? "danger" : "ghost"
                                               text: app.confirmForget === wrow.modelData.uuid ? "Really forget?" : "Forget"
                                               onClicked: {
                                                   if (app.confirmForget === wrow.modelData.uuid) { app.confirmForget = ""; app.act(["wifi", "forget", wrow.modelData.uuid]) }
                                                   else app.confirmForget = wrow.modelData.uuid
                                               } }
                                }
                            }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf002"; title: "Networks nearby"
                        subtitle: "Pick a network. If it needs a password you type it right here; a wrong password shows a message and you can try again."
                        RowLayout {
                            spacing: 8
                            UiButton { theme: app.theme; icon: "\uf021"; text: app.scanning ? "Scanning..." : "Scan again"; active: !app.scanning; onClicked: app.scanWifi() }
                            Text { visible: app.joinMsg !== "" && app.joinSsid === ""; text: app.joinMsg; color: app.theme.red
                                   font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                        }
                        Text {
                            visible: !app.scanning && app.wifiList.length === 0
                            text: "No networks found. Is Wi-Fi switched on?"; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.wifiList
                            delegate: ColumnLayout {
                                id: nrow
                                required property var modelData
                                readonly property bool saved: { for (const w of app.st.wifi) if (w.name === modelData.ssid) return true; return false }
                                Layout.fillWidth: true; spacing: 0
                                Rectangle {
                                    Layout.fillWidth: true; implicitHeight: 48
                                    color: Qt.rgba(1, 1, 1, 0.03)
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                        spacing: 12
                                        Text { text: nrow.modelData.signal > 75 ? "\uf1eb" : (nrow.modelData.signal > 45 ? "\uf1eb" : "\uf1eb")
                                               color: nrow.modelData.signal > 60 ? app.theme.icon : (nrow.modelData.signal > 35 ? app.theme.fg : app.theme.dim)
                                               font.family: app.theme.font; font.pixelSize: app.theme.size + 2 }
                                        Text { text: nrow.modelData.ssid; color: app.theme.bright; elide: Text.ElideRight; Layout.fillWidth: true
                                               font.family: app.theme.font; font.pixelSize: app.theme.size }
                                        Text { visible: nrow.modelData.secure; text: "\uf023"; color: app.theme.dim
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                                        Text { text: nrow.modelData.signal + "%"; color: app.theme.dim; Layout.preferredWidth: 38; horizontalAlignment: Text.AlignRight
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                                        Text { visible: nrow.modelData.inUse; text: "Connected"; color: app.theme.icon
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                                        UiButton {
                                            visible: !nrow.modelData.inUse
                                            theme: app.theme; text: "Connect"; active: !app.joining
                                            onClicked: {
                                                app.joinMsg = ""
                                                if (nrow.modelData.secure && !nrow.saved) { app.joinSsid = nrow.modelData.ssid; pwBox.text = ""; pwBox.focusInput() }
                                                else app.joinWifi(nrow.modelData.ssid, "")
                                            }
                                        }
                                    }
                                }
                                // the password line, right under the network
                                Rectangle {
                                    visible: app.joinSsid === nrow.modelData.ssid
                                    Layout.fillWidth: true; implicitHeight: pwCol.implicitHeight + 20
                                    color: Qt.rgba(1, 1, 1, 0.05)
                                    ColumnLayout {
                                        id: pwCol
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
                                        spacing: 8
                                        Text {
                                            visible: app.joinMsg !== ""
                                            Layout.fillWidth: true; text: app.joinMsg; color: app.theme.red; font.bold: true; wrapMode: Text.Wrap
                                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                                        }
                                        RowLayout {
                                            spacing: 8
                                            UiInput { id: pwBox; theme: app.theme; secret: true; placeholder: "Password for " + nrow.modelData.ssid
                                                      Layout.fillWidth: true; maxLength: 128
                                                      onAccepted: if (text !== "") app.joinWifi(nrow.modelData.ssid, text) }
                                            UiButton { theme: app.theme; kind: "primary"; text: app.joining ? "Connecting..." : "Connect"; active: !app.joining
                                                       onClicked: if (pwBox.text !== "") app.joinWifi(nrow.modelData.ssid, pwBox.text) }
                                            UiButton { theme: app.theme; kind: "ghost"; text: "Cancel"; onClicked: { app.joinSsid = ""; app.joinMsg = "" } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf023"; title: "Private DNS"
                        subtitle: "Encrypted DNS (DNS-over-TLS) for the whole system. Pick one provider, or turn it off to go back to your network's own DNS."
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: [ { n: "AdGuard (blocks ads)", h: "dns.adguard-dns.com" },
                                         { n: "AdGuard (no filter)", h: "unfiltered.adguard-dns.com" },
                                         { n: "AdGuard Family", h: "family.adguard-dns.com" },
                                         { n: "Cloudflare", h: "cloudflare-dns.com" },
                                         { n: "Google", h: "dns.google" },
                                         { n: "Quad9", h: "dns.quad9.net" } ]
                                delegate: UiButton {
                                    id: dbtn
                                    required property var modelData
                                    readonly property bool mine: app.dnsBusy === modelData.h
                                    theme: app.theme
                                    text: mine ? "Switching... " + app.dnsSecs + " s" : modelData.n
                                    kind: (app.dnsBusy !== "" ? mine : app.st.dnsHost === modelData.h) ? "primary" : "secondary"
                                    active: app.dnsBusy === ""
                                    onClicked: app.setDns(modelData.h)
                                }
                            }
                            UiButton {
                                theme: app.theme; kind: "danger"
                                text: app.dnsBusy === "stop" ? "Turning off... " + app.dnsSecs + " s" : "Turn off"
                                active: app.dnsBusy === "" && app.st.dnsOn
                                onClicked: app.setDns("stop")
                            }
                        }
                        UiBusyBar { Layout.fillWidth: true; theme: app.theme; running: app.dnsBusy !== "" }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.dnsBusy !== "" ? "Checking the server and restarting the network. This can take up to half a minute, and the internet drops for a moment."
                                  : app.dnsMsg !== "" ? app.dnsMsg
                                  : app.st.dnsOn ? "Using " + (app.st.dnsHost !== "" ? app.st.dnsHost : "a custom server") + ". Changing it asks for your password."
                                  : "Off: your network's own DNS is used. Changing it asks for your password."
                            color: (app.dnsBusy === "" && app.dnsMsg !== "") ? (app.dnsOk ? (app.dnsWarn ? "#e0af68" : app.theme.icon) : app.theme.red) : app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }

                    UiCard {
                        visible: app.st.netMerge.installed
                        theme: app.theme
                        icon: "\uf0ec"; title: "Net-merge"
                        subtitle: "Uses Wi-Fi and a phone (USB tethering) or an Ethernet cable at the same time, so downloads get the speed of all of them. It needs two connections that both have internet."
                        UiRow {
                            theme: app.theme; title: "Merge my connections"
                            subtitle: app.st.netMerge.running ? "Running. Its icon is in the tray: right-click it for speeds and options." : "Not running."
                            Toggle { theme: app.theme; on: app.st.netMerge.running
                                     onToggled: app.act(["netmerge", app.st.netMerge.running ? "stop" : "start"]) }
                        }
                        UiButton { theme: app.theme; text: "Show which connections it uses"; active: app.st.netMerge.running
                                   onClicked: app.act(["open", "netmerge"]) }
                    }
                }

                // =================================================== SOUND
                ColumnLayout {
                    visible: app.page === 3
                    Layout.fillWidth: true; spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf028"; title: "Where the sound goes"
                        Repeater {
                            model: app.st.sinks
                            delegate: Rectangle {
                                id: srow
                                required property var modelData
                                readonly property bool sel: modelData.name === app.st.defaultSink
                                Layout.fillWidth: true; implicitHeight: 42
                                color: sel ? Qt.rgba(1, 1, 1, 0.07) : (sarea.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                                Rectangle { width: 3; height: parent.height; color: app.theme.icon; visible: srow.sel }
                                Text { anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                       text: srow.modelData.desc; elide: Text.ElideRight
                                       color: srow.sel ? app.theme.bright : app.theme.fg
                                       font.family: app.theme.font; font.pixelSize: app.theme.size }
                                MouseArea { id: sarea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: app.act(["audio", "sink", srow.modelData.name]) }
                            }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf028"; title: "Laptop speakers too quiet?"
                        subtitle: "If headphones are loud but the speakers are weak, a hidden volume level is low. This raises every one of them to 100% and keeps it after a restart."
                        RowLayout {
                            spacing: 8
                            UiButton { theme: app.theme; kind: "primary"; icon: "\uf028"; text: "Raise all levels to 100%"; onClicked: app.act(["audio", "boost"]) }
                            UiButton { theme: app.theme; text: "Copy audio diagnostics"; onClicked: app.act(["audio", "diagnostics"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf1e6"; title: "Plug sounds"
                        subtitle: "A short sound when the charger or a USB device is plugged in or unplugged."
                        UiRow {
                            theme: app.theme; title: "Plug sounds"
                            subtitle: (app.st.plug.themeOk || app.st.plug.style === "custom") ? "Switch all of them on or off." : "The sound theme is missing: run the setup installer again."
                            Toggle { theme: app.theme; on: app.st.plug.enabled
                                     onToggled: app.act(["plug", "set", "enabled", app.st.plug.enabled ? "0" : "1"]) }
                        }
                        UiRow {
                            visible: app.hasBattery
                            theme: app.theme; title: "Charger"; subtitle: "When the charger is plugged in or pulled out."
                            UiButton { theme: app.theme; text: "Hear it"; onClicked: app.act(["plug", "test", "power"]) }
                            Toggle { theme: app.theme; on: app.st.plug.power
                                     onToggled: app.act(["plug", "set", "power", app.st.plug.power ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "USB devices"; subtitle: "Phones, sticks, mice, keyboards. Things built into the computer stay quiet."
                            UiButton { theme: app.theme; text: "Hear it"; onClicked: app.act(["plug", "test", "usb"]) }
                            Toggle { theme: app.theme; on: app.st.plug.usb
                                     onToggled: app.act(["plug", "set", "usb", app.st.plug.usb ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Sound"
                            subtitle: app.st.plug.style === "classic" ? "The standard power and device sounds."
                                      : app.st.plug.style === "device" ? "One device sound for everything."
                                      : app.st.plug.style === "soft" ? "Two quiet pops."
                                      : "Your own files: one for plugging in, one for unplugging."
                            UiSegment {
                                theme: app.theme; current: app.st.plug.style
                                options: [ { label: "Classic", value: "classic" }, { label: "Device", value: "device" },
                                           { label: "Soft", value: "soft" }, { label: "Custom", value: "custom" } ]
                                onPicked: v => app.act(["plug", "set", "style", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Volume"
                            UiSegment {
                                theme: app.theme; current: app.st.plug.volume
                                options: [ { label: "Quiet", value: 35 }, { label: "Normal", value: 70 }, { label: "Loud", value: 100 } ]
                                onPicked: v => app.act(["plug", "set", "volume", String(v)])
                            }
                        }
                        UiRow {
                            visible: app.st.plug.style === "custom"
                            theme: app.theme; title: "Your sounds"
                            subtitle: app.st.plug.customOk ? "Found plug and unplug files." : "Put a file named plug.ogg (or .wav, .mp3, .flac, .opus) and one named unplug.ogg in the folder."
                            UiButton { theme: app.theme; text: "Open the folder"; onClicked: app.act(["open", "plug-sounds"]) }
                        }
                    }
                }

                // =================================================== INPUT
                ColumnLayout {
                    visible: app.page === 4
                    Layout.fillWidth: true; spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf245"; title: "Mouse"
                        UiRow {
                            theme: app.theme; title: "Pointer speed"; subtitle: "Slower on the left, faster on the right."
                            Slider {
                                id: speed
                                theme: app.theme; width: 200
                                value: (app.st.input.mouseSens + 1) / 2
                                onMoved: v => { app.pendingSens = Math.round((v * 2 - 1) * 100) / 100; sensTimer.restart() }
                            }
                            Text { width: 42; horizontalAlignment: Text.AlignRight; color: app.theme.dim
                                   text: (app.st.input.mouseSens > 0 ? "+" : "") + app.st.input.mouseSens.toFixed(2)
                                   font.family: app.theme.font; font.pixelSize: app.theme.size - 2 }
                        }
                        UiRow {
                            theme: app.theme; title: "Acceleration"
                            subtitle: "Adaptive: a fast flick goes further. Flat: the cursor moves exactly as far as the mouse did."
                            UiSegment {
                                theme: app.theme; current: app.st.input.mouseAccel
                                options: [ { label: "Adaptive", value: "adaptive" }, { label: "Flat", value: "flat" } ]
                                onPicked: v => app.act(["input", "set", "mouse_accel", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Scroll speed"
                            UiSegment {
                                theme: app.theme; current: app.st.input.mouseScroll
                                options: [ { label: "Slow", value: 0.5 }, { label: "Normal", value: 1 }, { label: "Fast", value: 2 }, { label: "Very fast", value: 3 } ]
                                onPicked: v => app.act(["input", "set", "mouse_scroll", String(v)])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Natural scrolling"; subtitle: "The page follows the wheel, like a phone."
                            Toggle { theme: app.theme; on: app.st.input.mouseNatural; onToggled: app.act(["input", "set", "mouse_natural", app.st.input.mouseNatural ? "false" : "true"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Left-handed"; subtitle: "Swaps the left and right buttons."
                            Toggle { theme: app.theme; on: app.st.input.leftHanded; onToggled: app.act(["input", "set", "left_handed", app.st.input.leftHanded ? "false" : "true"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Mouse for games"
                            subtitle: "Flat profile for every real mouse, no acceleration. The touchpad is not touched."
                            Toggle { theme: app.theme; on: app.st.mouse; onToggled: app.act(["toggle-mouse"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf0c8"; title: "Touchpad"
                        UiRow {
                            theme: app.theme; title: "Natural scrolling"; subtitle: "Two fingers up moves the page up."
                            Toggle { theme: app.theme; on: app.st.input.tpNatural; onToggled: { app.touchpadNaturalChanged(!app.st.input.tpNatural); app.act(["input", "set", "tp_natural", app.st.input.tpNatural ? "false" : "true"]) } }
                        }
                        UiRow {
                            theme: app.theme; title: "Scroll speed"
                            UiSegment {
                                theme: app.theme; current: app.st.input.tpScroll
                                options: [ { label: "Slow", value: 0.3 }, { label: "Calm", value: 0.5 }, { label: "Normal", value: 0.8 }, { label: "Fast", value: 1.2 }, { label: "Very fast", value: 2 } ]
                                onPicked: v => app.act(["input", "set", "tp_scroll", String(v)])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Tap to click"
                            Toggle { theme: app.theme; on: app.st.input.tpTap; onToggled: app.act(["input", "set", "tp_tap", app.st.input.tpTap ? "false" : "true"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Ignore the touchpad while typing"
                            Toggle { theme: app.theme; on: app.st.input.tpDwt; onToggled: app.act(["input", "set", "tp_dwt", app.st.input.tpDwt ? "false" : "true"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf11c"; title: "Keyboard layouts"
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: app.st.layouts.split(",").filter(x => x !== "")
                                delegate: UiButton {
                                    required property var modelData
                                    readonly property bool last: app.st.layouts.split(",").filter(x => x !== "").length <= 1
                                    theme: app.theme; kind: "secondary"
                                    text: modelData + (last ? "" : "   \u2715")
                                    active: !last
                                    onClicked: app.act(["layout", "remove", modelData])
                                }
                            }
                            UiButton { theme: app.theme; kind: "primary"; text: "Add layout..."; onClicked: app.pickLayout() }
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: "Click a layout to remove it (one always stays). ALT + SHIFT switches between them."
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                }

                // =================================================== WIDGETS
                ColumnLayout {
                    visible: app.page === 5
                    Layout.fillWidth: true; spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf009"; title: "On the desktop and in the bar"
                        subtitle: "Net speed and media output are off until you switch them on."
                        Repeater {
                            model: app.widgets
                            delegate: UiRow {
                                required property var modelData
                                theme: app.theme; title: modelData.name
                                Toggle { theme: app.theme; on: modelData.enabled; onToggled: app.widgetToggled(modelData.id, !modelData.enabled) }
                            }
                        }
                        UiButton { theme: app.theme; icon: "\uf047"; text: "Move the widgets"; onClicked: app.moveWidgetsRequested() }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf017"; title: "Clock widget"
                        subtitle: "How the big clock on the desktop looks."
                        UiRow {
                            theme: app.theme; title: "Show the day"; subtitle: "FRIDAY in big letters."
                            Toggle { theme: app.theme; on: app.widgetOpts.clockDay !== false; onToggled: app.optionChanged("clockDay", !(app.widgetOpts.clockDay !== false)) }
                        }
                        UiRow {
                            theme: app.theme; title: "Show the date"; subtitle: "27 NOV 2026 under the day."
                            Toggle { theme: app.theme; on: app.widgetOpts.clockDate !== false; onToggled: app.optionChanged("clockDate", !(app.widgetOpts.clockDate !== false)) }
                        }
                        UiRow {
                            theme: app.theme; title: "24-hour time"; subtitle: "20:22 instead of 08:22 PM."
                            Toggle { theme: app.theme; on: app.widgetOpts.clock24h === true; onToggled: app.optionChanged("clock24h", !(app.widgetOpts.clock24h === true)) }
                        }
                        UiRow {
                            theme: app.theme; title: "Dashes around the time"; subtitle: "- 20:22 -"
                            Toggle { theme: app.theme; on: app.widgetOpts.clockDecor !== false; onToggled: app.optionChanged("clockDecor", !(app.widgetOpts.clockDecor !== false)) }
                        }
                        UiRow {
                            theme: app.theme; title: "Size"
                            UiSegment {
                                theme: app.theme; current: app.widgetOpts.clockSize ? app.widgetOpts.clockSize : 1
                                options: [ { label: "Small", value: 0.75 }, { label: "Normal", value: 1 }, { label: "Large", value: 1.3 } ]
                                onPicked: v => app.optionChanged("clockSize", v)
                            }
                        }
                    }
                }

                // =================================================== PRIVACY
                ColumnLayout {
                    visible: app.page === 6
                    Layout.fillWidth: true; spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf030"; title: "Camera"
                        subtitle: "Switching the camera off blocks it for every app (the driver is unloaded). Apps that run in a Flatpak sandbox can also be allowed or blocked one by one."
                        UiRow {
                            theme: app.theme; title: "Camera access"
                            subtitle: !app.camera.present ? "No camera found on this computer."
                                      : (app.camera.blocked ? "Off: no app can use the camera." : "On: apps may ask to use the camera.")
                            Toggle { theme: app.theme; on: !app.camera.blocked; opacity: app.camera.present ? 1 : 0.4
                                     onToggled: if (app.camera.present) app.act(["camera", app.camera.blocked ? "unblock" : "block"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Using the camera right now"
                            subtitle: app.camera.inUse.length > 0 ? app.camera.inUse.join(",  ") : "No app."
                            UiButton { theme: app.theme; text: "Refresh"; onClicked: app.loadCamera() }
                        }
                        Repeater {
                            model: app.camera.portal
                            delegate: UiRow {
                                id: crow
                                required property var modelData
                                theme: app.theme; title: modelData.app; subtitle: modelData.allowed ? "Allowed" : "Blocked"
                                Toggle { theme: app.theme; on: crow.modelData.allowed
                                         onToggled: app.act(["camera", "portal", crow.modelData.app, crow.modelData.allowed ? "no" : "yes"]) }
                            }
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: app.theme.dim
                            text: "Apps that are not sandboxed open the camera directly, so only the main switch above can stop them."
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf124"; title: "Location"
                        subtitle: "Switch the whole location service off, or choose which apps may ask where you are. Changing it asks for your password."
                        UiRow {
                            theme: app.theme; title: "Location services"
                            subtitle: app.st.locState === "missing" ? "GeoClue is not installed. Run the setup installer again (package: geoclue)."
                                      : app.st.locState === "off" ? "Off: no app can find out where you are."
                                      : "On: only the apps allowed below may ask."
                            Toggle { theme: app.theme; on: app.st.locState === "on"; opacity: app.st.locState === "missing" ? 0.4 : 1
                                     onToggled: if (app.st.locState !== "missing") app.act(["location", app.st.locState === "on" ? "off" : "on"]) }
                        }
                        Text {
                            opacity: app.st.locState === "on" ? 1 : 0.4
                            visible: app.st.geo.length === 0
                            text: "GeoClue lists no apps yet. Add one below."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.st.geo
                            delegate: UiRow {
                                id: grow
                                required property var modelData
                                opacity: app.st.locState === "on" ? 1 : 0.4
                                theme: app.theme; title: modelData.app; subtitle: modelData.allowed ? "Allowed" : "Blocked"
                                Toggle { theme: app.theme; on: grow.modelData.allowed
                                         onToggled: app.act(["geo", grow.modelData.app, grow.modelData.allowed ? "false" : "true"]) }
                            }
                        }
                        RowLayout {
                            spacing: 8
                            opacity: app.st.locState === "on" ? 1 : 0.4
                            UiInput { id: geoApp; theme: app.theme; placeholder: "App id, e.g. firefox"; implicitWidth: 260
                                      onAccepted: geoAdd.clicked() }
                            UiButton { id: geoAdd; theme: app.theme; text: "Allow this app"
                                       onClicked: { if (/^[A-Za-z0-9._-]+$/.test(geoApp.text)) { app.act(["geo", geoApp.text, "true"]); geoApp.text = "" } } }
                        }
                    }
                }

                // =================================================== APPS
                ColumnLayout {
                    visible: app.page === 7
                    Layout.fillWidth: true; spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\uf00a"; title: "Default apps"
                        subtitle: "Click Change, then pick the app. Type to search; apps that can open it are listed first, and every other app can be chosen too. Saved at once."
                        Text {
                            visible: app.appRoles.length === 0
                            text: "Loading..."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.appRoles
                            delegate: UiRow {
                                id: role
                                required property var modelData
                                theme: app.theme; title: role.modelData.label; subtitle: role.modelData.current
                                UiButton { theme: app.theme; text: "Change"; onClicked: app.pickApp(role.modelData) }
                            }
                        }
                        Timer { id: reloadApps; interval: 900; onTriggered: app.loadApps() }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf15b"; title: "By file type"
                        subtitle: "For one exact kind of file: type its ending (docx, xlsx, mkv, png) or a name (pdf, image/png), then pick the app."
                        UiInput {
                            id: mimeFilter; theme: app.theme; Layout.fillWidth: true
                            placeholder: "Search, e.g. docx, xlsx, pdf, mkv, png"
                            onTextChanged: mimeDebounce.restart()
                        }
                        Timer { id: mimeDebounce; interval: 300; onTriggered: app.searchMimes(mimeFilter.text) }
                        Timer { id: mimeRefresh; interval: 900; onTriggered: app.searchMimes(mimeFilter.text) }
                        Repeater {
                            model: app.mimeResults
                            delegate: UiRow {
                                id: mrow
                                required property var modelData
                                theme: app.theme; title: mrow.modelData.mime; subtitle: mrow.modelData.current !== "" ? mrow.modelData.current : "not set"
                                UiButton { theme: app.theme; text: "Change"; onClicked: app.pickMime(mrow.modelData.mime) }
                            }
                        }
                        Text {
                            visible: mimeFilter.text.trim() !== "" && app.mimeResults.length === 0
                            text: "No file type matches."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 2
                        }
                    }
                }

                // =================================================== SHORTCUTS
                ColumnLayout {
                    visible: app.page === 8
                    Layout.fillWidth: true; spacing: 16

                    Rectangle {
                        visible: app.bindMsg !== ""
                        Layout.fillWidth: true; implicitHeight: 44
                        color: app.bindMsg.startsWith("Saved") ? Qt.rgba(0.05, 0.73, 0.84, 0.12) : Qt.rgba(0.97, 0.46, 0.56, 0.14)
                        border.width: 1; border.color: app.bindMsg.startsWith("Saved") ? app.theme.icon : app.theme.red
                        Text { anchors { fill: parent; leftMargin: 16; rightMargin: 12 } verticalAlignment: Text.AlignVCenter
                               text: app.bindMsg; color: app.theme.bright; elide: Text.ElideRight
                               font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf11c"; title: "Your shortcuts"
                        subtitle: "Click Change, then press the keys you want. Combinations that are already taken are refused with the name of what uses them."
                        Repeater {
                            model: app.binds
                            delegate: UiRow {
                                id: brow
                                required property var modelData
                                theme: app.theme; title: modelData.desc
                                Rectangle {
                                    implicitWidth: kt.implicitWidth + 22; implicitHeight: 30
                                    color: app.captureId === brow.modelData.id ? Qt.rgba(0.88, 0.69, 0.41, 0.16) : Qt.rgba(0, 0, 0, 0.28)
                                    border.width: 1; border.color: app.captureId === brow.modelData.id ? "#e0af68" : Qt.rgba(1, 1, 1, 0.12)
                                    Text { id: kt; anchors.centerIn: parent
                                           text: app.captureId === brow.modelData.id ? "Press the new keys..." : brow.modelData.keys
                                           color: brow.modelData.custom ? app.theme.icon : app.theme.bright; font.bold: true
                                           font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                                }
                                UiButton {
                                    theme: app.theme; text: app.captureId === brow.modelData.id ? "Cancel" : "Change"
                                    onClicked: { app.bindMsg = ""; app.captureId = (app.captureId === brow.modelData.id ? "" : brow.modelData.id) }
                                }
                            }
                        }
                        UiButton {
                            theme: app.theme; kind: "danger"; text: "Reset every shortcut to the default"
                            onClicked: app.callApi(["binds", "reset"], t => { app.bindMsg = "Saved: all shortcuts are back to the defaults"; app.loadBinds() })
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf023"; title: "Built in (cannot be changed)"
                        subtitle: "Window, workspace and layout keys that always work."
                        Repeater {
                            model: app.fixedBinds
                            delegate: UiRow {
                                required property var modelData
                                theme: app.theme; title: modelData.desc
                                Text { text: modelData.keys; color: app.theme.dim; font.bold: true
                                       font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                            }
                        }
                    }
                }

                // =================================================== SYSTEM
                ColumnLayout {
                    visible: app.page === 9
                    Layout.fillWidth: true; spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf023"; title: "Password dialog"
                        subtitle: "The window that asks for your password (pkexec, GParted, Ventoy...)."
                        UiRow {
                            theme: app.theme; title: "Style"
                            UiSegment {
                                theme: app.theme; current: app.st.polkitClassic ? "classic" : "themed"
                                options: [ { label: "Themed", value: "themed" }, { label: "Classic", value: "classic" } ]
                                onPicked: v => app.act(["polkit", v])
                            }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf0d0"; title: "Animations"
                        subtitle: "How windows open and close, how workspaces change, how menus fade. Applies at once."
                        UiRow {
                            theme: app.theme; title: "Preset"
                            subtitle: app.st.animations.preset === "off" ? "No animations at all."
                                      : app.st.animations.preset === "sharp" ? "Short and crisp. The default."
                                      : app.st.animations.preset === "classic" ? "Hyprland's own animations, as they were before."
                                      : app.st.animations.preset === "calm" ? "Quiet fades, easy on the eyes."
                                      : app.st.animations.preset === "smooth" ? "Longer, softer landings."
                                      : "Windows bounce in, workspaces slide across."
                            UiSegment {
                                theme: app.theme; current: app.st.animations.preset
                                options: [ { label: "Off", value: "off" }, { label: "Sharp", value: "sharp" }, { label: "Classic", value: "classic" },
                                           { label: "Calm", value: "calm" }, { label: "Smooth", value: "smooth" }, { label: "Playful", value: "playful" } ]
                                onPicked: v => app.act(["animations", "preset", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Window style"; subtitle: "How a window appears. Auto uses the preset's own."
                            UiSegment {
                                theme: app.theme; current: app.st.animations.window
                                options: [ { label: "Auto", value: "auto" }, { label: "Pop", value: "pop" }, { label: "Slide", value: "slide" },
                                           { label: "Gnome", value: "gnome" }, { label: "Fade", value: "fade" } ]
                                onPicked: v => app.act(["animations", "window", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Workspace style"; subtitle: "How the screen changes when you switch workspace."
                            UiSegment {
                                theme: app.theme; current: app.st.animations.workspace
                                options: [ { label: "Auto", value: "auto" }, { label: "Slide", value: "slide" }, { label: "Vertical", value: "vertical" },
                                           { label: "Fade", value: "fade" }, { label: "Slide + fade", value: "slidefade" } ]
                                onPicked: v => app.act(["animations", "workspace", v])
                            }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf10b"; title: "Phone"
                        subtitle: "Plug the phone in, unlock it and choose File transfer: its files appear in the folder " + app.st.phone.dir + ", ready for yazi. USB sticks are not touched."
                        UiRow {
                            theme: app.theme; title: "Mount phones automatically"
                            subtitle: app.st.phone.tool ? "Switch it off if you never want a phone mounted by itself." : "jmtpfs is missing: run the setup installer again."
                            Toggle { theme: app.theme; on: app.st.phone.auto; onToggled: app.act(["phone", "toggle"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Folder"
                            subtitle: app.st.phone.dir === "/home/Phone" ? "/home/Phone: made once with your password. It stays as an empty folder when no phone is connected."
                                                                         : "~/Phone: inside your home folder, removed again when the phone is gone."
                            UiSegment {
                                theme: app.theme; current: app.st.phone.dir === "/home/Phone" ? "system" : "home"
                                options: [ { label: "~/Phone", value: "home" }, { label: "/home/Phone", value: "system" } ]
                                onPicked: v => app.act(["phone", "setdir", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: app.st.phone.mounted ? "A phone is mounted" : "No phone mounted"
                            subtitle: app.st.phone.mounted ? app.st.phone.dir : "Connect it, unlock it and choose File transfer, or press Mount now."
                            UiButton { theme: app.theme; text: "Mount now"; visible: !app.st.phone.mounted; onClicked: app.act(["phone", "mount"]) }
                            UiButton { theme: app.theme; text: "Open in yazi"; visible: app.st.phone.mounted; kind: "primary"; onClicked: app.act(["open", "phone"]) }
                            UiButton { theme: app.theme; text: "Unmount"; kind: app.st.phone.mounted ? "danger" : "secondary"; active: app.st.phone.mounted; onClicked: app.act(["phone", "umount"]) }
                        }
                        UiButton { theme: app.theme; kind: "ghost"; text: "It does not work: copy diagnostics"; onClicked: app.act(["phone", "diagnose"]) }
                    }
                    UiCard {
                        visible: app.hasBattery
                        theme: app.theme
                        icon: "\uf240"; title: "Battery"
                        UiRow {
                            theme: app.theme; title: "Low battery warnings"
                            subtitle: "A notification at 20%, 10% and 5% while the laptop runs on battery."
                            Toggle { theme: app.theme; on: app.st.batteryWarn; onToggled: app.act(["battery-warn", "toggle"]) }
                        }
                        UiButton { theme: app.theme; text: "Show me the three warnings (20%, 10%, 5%)"; onClicked: app.act(["battery-warn", "test"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf1f8"; title: "Free up disk space"
                        subtitle: "Removes the package cache, old logs and other leftovers. Opens in a terminal so you see what happens."
                        UiButton { theme: app.theme; icon: "\uf1f8"; text: "Clean up the system"; onClicked: app.act(["open", "cleanup"]) }
                    }
                }
            }
        }
    }

    PickerDialog {
        id: picker
        theme: app.theme
        onPicked: value => app.picked(value)
    }
}
