// SettingsApp.qml - the Settings app (SUPER + I). A sidebar with pages; every page is made of cards with plain-language rows.
// It only draws: reading and changing things is done by scripts/settings-api.sh (see that file).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: app
    property bool open: false                      // shell.qml: should Settings be shown?
    required property var theme
    property var widgets: []                       // [{ id, name, enabled }] from shell.qml
    signal closeRequested()
    property bool powerModes: false
    property bool keepAwake: false
    signal keepAwakePicked(bool on)
    property bool gameMode: false
    signal gameModePicked(bool on)
    property bool showUpdates: true
    property int updateCount: 0
    signal showUpdatesPicked(bool on)
    signal undoUpdateRequested()
    signal updateRequested()
    property var widgetOpts: ({})
    signal optionChanged(string key, var value)
    signal widgetToggled(string id, bool on)
    signal moveWidgetsRequested()
    signal animPicked(string key, string value)    // Animations: the shell's own effects follow at once
    signal displayPicked(string kind, var value)   // something was chosen in the picker for the Display page
    signal mimeChanged()

    // A page is built the first time you open it and then kept. (All twelve used to be built when the bar started, and every page
    // took part in every update of the state.)
    component PageLoader: Loader {
        id: pl
        property int no: 0
        property bool seen: false
        readonly property bool here: app.open && app.page === no
        onHereChanged: if (here) seen = true
        Component.onCompleted: if (here) seen = true
        active: seen
        visible: app.page === no
        Layout.fillWidth: true
    }

    readonly property string api: Quickshell.env("HOME") + "/.config/hypr/scripts/settings-api.sh"
    property int page: 0
    property var st: ({ night: false, mouse: false, polkitClassic: false, batteryWarn: true, animations: { preset: "sharp", speed: "normal", window: "auto", workspace: "auto", popup: "grow", blink: "smooth", trail: "short", glide: "on" }, stretch: { enabled: false, width: 1440, height: 1080 },
                        layouts: "", screenMode: "extend", screens: 1, appearance: { font: "JetBrainsMono Nerd Font", termFont: "JetBrainsMono Nerd Font", cursor: "default", cursorSize: 24, palette: "tokyo-night", accent: "", transparency: true, glass: "subtle", blur: true }, dnsOn: false, dnsHost: "", locState: "on", plug: { enabled: true, power: true, usb: true, style: "classic", volume: 70, themeOk: true, customOk: false }, usb: { auto: false, dir: "system", helper: false, drives: [] }, phone: { auto: true, mounted: false, tool: true, dir: "/home/Phone", list: [] }, netMerge: { installed: false, running: false, autostart: false, version: "", latest: "", update: false }, wifiRadio: true, airplane: false, vpns: [], power: { screen: 0, lock: 0, sleep: 0 }, clipboard: { on: true, count: 0 }, bt: { present: false, powered: false, discoverable: false, name: "", devices: [] }, notify: { dnd: false, seconds: 10, position: "top-right", sound: false, muted: [], apps: [] }, sound: { outputs: [], inputs: [], cards: [], apps: [], defaultOutput: "", defaultInput: "", boost: false }, input: { mouseSens: 0, mouseAccel: "adaptive", mouseNatural: false, mouseScroll: 1, leftHanded: false, tpNatural: true, tpTap: true, tpDwt: true, tpScroll: 0.5 }, monitors: [], geo: [], wifi: [], sinks: [], defaultSink: "", dns: "" })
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
    property string confirmForget: ""

    // data that is loaded when its page opens (kept apart from the quick "state")
    property var camera: ({ present: false, blocked: false, inUse: [], portal: [] })
    property var wifiList: []                      // scripts/wifi.sh list
    property bool scanning: false
    property string joiningSsid: ""                // the network being connected now
    property string joinMsg: ""
    property string joinMsgSsid: ""
    property bool joinNeedPw: false
    property string wifiReport: ""
    property string nmBusy: ""                     // net-merge: "update" while it updates
    property string nmMsg: ""
    property var appRoles: []
    property var mimes: []
    property var binds: []
    property var fixedBinds: []
    property string captureId: ""                  // the shortcut that is waiting for new keys
    property string bindMsg: ""              // uuid of the Wi-Fi network that asks "really forget?"

    // the order in the sidebar (the numbers are the pages above: new pages are added at the end, so nothing else moves)
    readonly property var sideOrder: [0, 1, 2, 10, 3, 11, 4, 5, 6, 7, 8, 9]
    readonly property var pages: [
        { name: "Display",  icon: "\uf108", desc: "Screens, resolution, scale and night mode" },
        { name: "Appearance", icon: "\uf1fc", desc: "Colours, glass, animations, fonts and cursor" },
        { name: "Network",  icon: "\uf1eb", desc: "Wi-Fi, VPN and DNS" },
        { name: "Sound",    icon: "\uf028", desc: "Outputs, microphones and app volumes" },
        { name: "Input",    icon: "\uf245", desc: "Mouse, touchpad and keyboard" },
        { name: "Widgets",  icon: "\uf009", desc: "Desktop and top bar" },
        { name: "Privacy",  icon: "\uf124", desc: "Clipboard, camera and location" },
        { name: "Apps",     icon: "\uf00a", desc: "Default apps, Android apps and file types" },
        { name: "Shortcuts", icon: "\uf11c", desc: "Keyboard shortcuts" },
        { name: "System",   icon: "\uf013", desc: "Power, sleep, battery and cleanup" },
        { name: "Devices",  icon: "\uf287", desc: "Bluetooth, phone and USB drives" },
        { name: "Notifications", icon: "\uf0f3", desc: "Popups, position and apps" }
    ]

    // on the screen you are using; stays there while it is open. If that screen is switched off, it moves to the first one.
    property string onScreen: ""
    screen: { for (const s of Quickshell.screens) if (s.name === app.onScreen) return s; return Quickshell.screens[0] }
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "krmv-ui"             // drawn and animated here: Hyprland adds no second animation (conf/rules.lua)
    visible: rev.alive
    Reveal { id: rev; theme: app.theme; open: app.open; showMs: 170; from: 0.96 }
    color: "transparent"

    onOpenChanged: if (open) { dispMsg = ""; pageEntered() } else { captureId = ""; picker.close() }
    onPageChanged: {
        flick.contentY = 0
        if (open && theme.motion) { fade.stop(); pageCol.opacity = 0; fadeWait.restart() }      // the window itself is still opening: one effect is enough
        if (open) pageEntered()
    }
    Timer { id: fadeWait; interval: 12; onTriggered: fade.restart() }            // after the page has been built, so no frame is skipped
    function pageEntered() {
        refresh()
        if (page !== 2 && dnsBusy === "") dnsMsg = ""
        if (page === 1) loadCursors()
        if (page === 2) loadWifi(wifiList.length === 0)
        if (page === 6) loadCamera()
        if (page === 7) loadApps()
        if (page === 7) loadAndroid()
        if (page === 8) loadBinds()
    }
    // every page slides in a little and fades in
    ParallelAnimation {
        id: fade
        NumberAnimation { target: pageCol; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: pageCol; property: "y"; from: 38; to: 28; duration: 190; easing.type: Easing.OutCubic }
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
                        { fontPreview: true, hint: kind === "terminal" ? "Fixed-width fonts only" : "" })
        })
    }
    function pickLayout() {
        pickKind = "layout"
        callApi(["layout", "available"], t => {
            const names = parse(t, [])
            picker.open("Add a keyboard layout", names.map(n => ({ label: n, value: n })), { hint: "us, ru, de, fr, uz, tr ..." })
        })
    }
    // slow actions (Bluetooth pairing, scanning, VPN on/off: up to 30 s) get their own process, so every other button keeps working
    property var slowQueue: []
    property string slowKey: ""                    // what is running now (a device address, a VPN uuid, "scan")
    property var slowMsgs: ({})                    // the last answer per card: { bt: "...", vpn: "..." }
    function slow(args, key) {
        slowQueue = slowQueue.concat([{ args: args, key: key }])
        if (!slowProc.running) nextSlow()
    }
    function nextSlow() {
        if (slowQueue.length === 0) { slowKey = ""; return }
        const j = slowQueue[0]; slowQueue = slowQueue.slice(1)
        slowKey = j.key; slowProc.card = j.args[0]
        slowProc.command = ["sh", app.api].concat(j.args)
        slowProc.running = true
    }
    Process {
        id: slowProc
        property string card: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const r = app.parse(text, null)
                const m = Object.assign({}, app.slowMsgs)
                m[slowProc.card] = (r && r.msg) ? r.msg : ""
                app.slowMsgs = m
                app.lastState = ""; app.refresh()
                if (slowProc.card === "android") app.loadAndroid()
                app.nextSlow()
            }
        }
    }
    function addVpn() {
        callApi(["vpn", "files"], t => {
            const files = app.parse(t, [])
            if (files.length === 0) { const m = Object.assign({}, app.slowMsgs); m.vpn = "No .ovpn or WireGuard .conf file found in Downloads, Documents or your home folder. Put it there first."; app.slowMsgs = m; return }
            app.pickKind = "vpn"
            picker.open("Add a VPN", files.map(f => ({ label: f.replace(Quickshell.env("HOME"), "~"), value: f })), { hint: "Files in Downloads, Documents and your home folder" })
        })
    }
    function restoreBackup() {
        callApi(["backup", "files"], t => {
            const files = app.parse(t, [])
            if (files.length === 0) { const m = Object.assign({}, app.slowMsgs); m.backup = "No krmv-settings file found in your home folder, Downloads, Documents or on a USB drive."; app.slowMsgs = m; return }
            app.pickKind = "backup"
            picker.open("Restore settings", files.map(f => ({ label: f.replace(Quickshell.env("HOME"), "~"), value: f })), { hint: "" })
        })
    }
    function pickProfile(card) {
        pickKind = "profile:" + card.name
        picker.open("Mode of " + card.desc, card.profiles.map(p => ({ label: p.desc + (p.name === card.active ? "   (now)" : ""), value: p.name })), { hint: "" })
    }
    function picked(value) {
        if (pickKind === "backup") { slow(["backup", "import", value], "import"); return }
        if (pickKind === "android") { slow(["android", "add", value], "add"); return }
        if (pickKind === "vpn") { slow(["vpn", "import", value], "import"); return }
        if (pickKind.indexOf("profile:") === 0) { act(["sound", "profile", pickKind.substring(8), value]); return }
        if (pickKind.indexOf("disp:") === 0) { displayPicked(pickKind.substring(5), value); return }
        if (pickKind === "layout") { act(["layout", "add", value]); return }
        if (pickKind.indexOf("role:") === 0) { callApi(["apps", "set", pickKind.substring(5), value], t => app.takeApps(t)); return }
        if (pickKind.indexOf("mime:") === 0) { callApi(["mime", "set", pickKind.substring(5), value], t => app.takeApps(t)); return }
        if (pickKind === "use") { callApi(["apps", "use", value], t => app.takeApps(t)); return }
        act(["appearance", "set", pickKind === "terminal" ? "term_font" : "font", value])
        fontMsg = "Font changed to " + value + "."
    }
    function loadCursors() { callApi(["appearance", "cursors"], t => { app.cursors = parse(t, []) }) }
    function parse(text, fallback) { try { return JSON.parse(text) } catch (e) { return fallback } }

    function loadCamera() { callApi(["camera", "state"], t => { app.camera = parse(t, app.camera) }) }
    // Wi-Fi has its own processes (a connection can take 25 s; the shared queue would freeze every other button meanwhile)
    function loadWifi(scan) {
        if (wifiListProc.running) return
        scanning = scan === true
        wifiListProc.command = ["sh", app.api, "wifi", "list"].concat(scan === true ? ["scan"] : [])
        wifiListProc.running = true
    }
    Process {
        id: wifiListProc
        stdout: StdioCollector { onStreamFinished: { app.wifiList = app.parse(text, app.wifiList); app.scanning = false } }
    }
    Timer { interval: 12000; repeat: true; running: app.open && app.page === 2 && app.joiningSsid === ""; onTriggered: app.loadWifi(false) }
    function joinWifi(ssid, pass) {
        joiningSsid = ssid; joinMsg = ""; joinMsgSsid = ""; joinNeedPw = false
        if (wifiJoinProc.running) wifiJoinProc.running = false      // clicked another network: switch to the new one
        wifiJoinProc.command = ["sh", app.api, "wifi", "join", ssid, pass]
        wifiJoinProc.running = true
    }
    Process {
        id: wifiJoinProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return                          // stopped: another network was clicked
                const r = app.parse(text, { ok: false, msg: "No answer from NetworkManager.", needPassword: false })
                const ssid = app.joiningSsid
                app.joiningSsid = ""
                if (!r.ok) { app.joinMsg = r.msg; app.joinMsgSsid = ssid; app.joinNeedPw = r.needPassword === true }
                app.loadWifi(false); app.refresh()
            }
        }
    }
    property string hotMsg: ""
    property bool hotOk: true
    Process {                                      // a hotspot can take 25 s to start, so it does not use the shared queue
        id: hotProc
        stdout: StdioCollector { onStreamFinished: { const r = app.parse(text, { ok: false, msg: "No answer from NetworkManager." }); app.hotOk = r.ok; app.hotMsg = r.msg } }
        onExited: { app.lastState = ""; app.refresh(); wifiReload.restart() }
    }
    function wifiAct(args) { act(["wifi"].concat(args)); wifiReload.restart() }
    Timer { id: wifiReload; interval: 900; onTriggered: app.loadWifi(false) }
    // net-merge update: a download + a password dialog, so it runs on its own too
    function updateNetMerge() {
        if (nmBusy !== "") return
        // no newer version known yet: only ask GitHub first; the button then turns into "Update"
        nmBusy = st.netMerge.update ? "update" : "check"; nmMsg = ""
        nmProc.command = ["sh", app.api, "netmerge"].concat(nmBusy === "update" ? ["update"] : ["check", "force"]); nmProc.running = true
    }
    Process {
        id: nmProc
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim()
                if (app.nmBusy === "check") app.nmMsg = t === "" ? "Could not reach GitHub. Is the internet on?" : ""
                else app.nmMsg = t
                app.nmBusy = ""; app.lastState = ""; app.refresh()
            }
        }
    }
    // Default apps (scripts/default-apps.py). Every change answers with the new list, read back from what was really saved: never a guess.
    property var appList: []                       // all installed apps: { file, name, icon, hidden }
    property string appsMsg: ""
    property string openRole: ""                   // the role whose file types are shown
    property var roleTypes: []
    function takeApps(t) {
        const o = parse(t, null)
        if (!o) return
        if (o.error) { appsMsg = o.error; return }
        appsMsg = o.msg || ""
        appRoles = o.roles; appList = o.apps
        if (openRole !== "") showTypes(openRole)
        mimeChanged()
    }
    function loadApps() { callApi(["apps", "list"], t => takeApps(t)) }
    function showTypes(id) { openRole = id; callApi(["apps", "types", id], t => { if (app.openRole === id) app.roleTypes = parse(t, []) }) }
    // the fitting apps first, then all others; also a program that is in no list can be typed in
    function chooseApp(kind, title, rec, now) {
        pickKind = kind
        const best = rec.map(f => app.appList.find(a => a.file === f)).filter(a => a)
        const rest = appList.filter(a => !a.hidden && rec.indexOf(a.file) < 0)
        const item = (a, sec) => ({ label: a.name, value: a.file, icon: a.icon, section: sec, now: a.file === now })
        picker.open(title, best.map(a => item(a, "Recommended")).concat(rest.map(a => item(a, "All apps"))),
                    { commands: true, hint: "Not in the list? Type a command or the path of a program." })
    }
    property var android: ({ ready: false, apps: [] })                // Android apps (scripts/android.sh)
    function loadAndroid() { callApi(["android", "state"], t => { app.android = parse(t, app.android) }) }
    function addAndroid() {
        callApi(["android", "files"], t => {
            const files = app.parse(t, [])
            if (files.length === 0) { const m = Object.assign({}, app.slowMsgs); m.android = "No .apk file found in Downloads, Documents, your home folder or on a USB drive."; app.slowMsgs = m; return }
            app.pickKind = "android"
            picker.open("Add an Android app", files.map(f => ({ label: f.replace(Quickshell.env("HOME"), "~"), value: f })), { hint: "" })
        })
    }
    // File types: the search asks the backend (by extension or by name: docx, pdf, image/png); the results are listed below the box
    property var mimeResults: []
    function searchMimes(text) {
        if (text.trim() === "") { mimeResults = []; return }
        callApi(["mime", "find", text.trim()], t => { app.mimeResults = parse(t, []) })
    }
    function pickMime(row) {
        callApi(["mime", "candidates", row.mime], t => chooseApp("mime:" + row.mime, row.ext !== "" ? row.ext : row.desc, parse(t, []), row.file))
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
    Timer { interval: 4000; running: app.open; repeat: true
            onTriggered: { if (!actProc.running) app.refresh(); if (app.page === 6) app.loadCamera() } }

    // ---- display changes (DisplayPage.qml): Apply tries the whole layout, then 15 seconds to keep it or it goes back by itself ----
    property bool dispPending: false
    property int dispLeft: 0
    property string dispMsg: ""
    signal identifyScreens()
    property bool dispApplying: false              // display.sh is changing the screens and checking the result
    function applyDisplay(lines) {
        dispMsg = ""; dispApplying = true
        callApi(["display", "apply", lines], t => {
            const r = t.trim()
            if (r === "ok") { app.dispPending = true; app.dispLeft = 15 }
            else app.dispMsg = r !== "" ? r : "Hyprland did not answer."
            app.reloadScreens()
        })
    }
    function resetDisplay() {
        dispMsg = ""; dispApplying = true
        callApi(["display", "reset"], t => { if (t.trim() === "ok") { app.dispPending = true; app.dispLeft = 15 } else app.dispMsg = t.trim(); app.reloadScreens() })
    }
    // the page keeps showing the draft until the new state of the screens is here (it used to jump back to the old values for a moment)
    function reloadScreens() {
        callApi(["state", "0"], t => { const s = app.parse(t, null); if (s) { app.st = Object.assign({}, app.st, s); app.lastState = "" } app.dispApplying = false })
    }
    function displayModeTo(id) {
        dispMsg = ""; dispApplying = true
        callApi(["displaymode", id], t => { app.dispMsg = t.trim(); app.reloadScreens() })
    }
    function forgetMode(screen, mode) { callApi(["display", "forget", screen, mode], t => app.reloadScreens()) }
    function keepDisplay() { if (!dispPending) return; dispPending = false; act(["display", "keep"]) }
    function revertDisplay() {
        if (!dispPending) return
        dispPending = false; dispApplying = true
        callApi(["display", "revert"], t => app.reloadScreens())
    }
    Timer { interval: 1000; running: app.dispPending; repeat: true
        onTriggered: { app.dispLeft -= 1; if (app.dispLeft <= 0) app.revertDisplay() } }

    // pointer speed: send the value shortly after you stop dragging
    property real pendingSens: 0
    Timer { id: sensTimer; interval: 160; onTriggered: app.act(["input", "set", "mouse_sens", String(app.pendingSens)]) }

    // ---- window ----
    Shortcut { sequence: "Escape"; enabled: app.captureId === "" && !picker.showing; onActivated: app.closeRequested() }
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
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); opacity: rev.v; MouseArea { anchors.fill: parent; onClicked: app.closeRequested() } }

    Rectangle {
        id: win
        anchors.centerIn: parent
        opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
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
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Qt.rgba(1, 1, 1, 0.06) }
            Rectangle {                                  // the mark of the open page slides to the next one
                readonly property Item at: { sideRep.count; return sideRep.itemAt(app.sideOrder.indexOf(app.page)) }
                z: 1; width: 3; x: 14; color: app.theme.icon
                y: at ? sideCol.y + at.y : 0; height: at ? at.height : 0
                Behavior on y { enabled: app.theme.motion && rev.v === 1; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
            ColumnLayout {
                id: sideCol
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
                    id: sideRep
                    model: app.sideOrder
                    delegate: Rectangle {
                        id: item
                        required property int modelData                      // the page number
                        readonly property int index: modelData
                        readonly property var pg: app.pages[modelData]
                        readonly property bool sel: app.page === index
                        Layout.fillWidth: true; Layout.preferredHeight: 40
                        color: sel ? Qt.rgba(1, 1, 1, 0.07) : (hov.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Row {
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            spacing: 14
                            Text { width: 20; horizontalAlignment: Text.AlignHCenter; text: item.pg.icon
                                   color: item.sel ? app.theme.icon : app.theme.dim
                                   font.family: app.theme.font; font.pixelSize: app.theme.size + 1 }
                            Text { text: item.pg.name; color: item.sel ? app.theme.bright : app.theme.fg; font.bold: item.sel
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

        // where you are on a long page
        Rectangle {
            visible: flick.contentHeight > flick.height + 1
            anchors { right: parent.right; rightMargin: 3 }
            z: 2; width: 3; color: flick.moving ? app.theme.icon : Qt.rgba(1, 1, 1, 0.18)
            Behavior on color { ColorAnimation { duration: 160 } }
            height: Math.max(40, flick.height * flick.height / Math.max(1, flick.contentHeight))
            y: (flick.height - height) * Math.max(0, Math.min(1, flick.contentY / Math.max(1, flick.contentHeight - flick.height)))
        }
        Item { id: displayBar; z: 3; anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 1 } }      // Display: Apply / Keep
        // ===== page =====
        Flickable {
            id: flick
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            contentWidth: width
            contentHeight: pageCol.implicitHeight + 64 + (displayBar.children.length > 0 && displayBar.children[0].visible ? 62 : 0)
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
                PageLoader { no: 0; sourceComponent: ColumnLayout {
                    spacing: 16

                    DisplayPage {
                        id: displayPage
                        Connections { target: app; function onDisplayPicked(kind, value) { displayPage.picked(kind, value) } }
                        theme: app.theme
                        monitors: app.st.monitors
                        screenMode: app.st.screenMode
                        screens: app.st.screens
                        pending: app.dispPending
                        pendingLeft: app.dispLeft
                        message: app.dispMsg
                        applying: app.dispApplying
                        barHost: displayBar
                        onForgetRequested: (screen, mode) => app.forgetMode(screen, mode)
                        onModeRequested: id => app.displayModeTo(id)
                        onApplyRequested: lines => app.applyDisplay(lines)
                        onKeepRequested: app.keepDisplay()
                        onRevertRequested: app.revertDisplay()
                        onResetRequested: app.resetDisplay()
                        onIdentifyRequested: app.identifyScreens()
                        onPickRequested: (kind, title, items, hint) => { app.pickKind = "disp:" + kind; picker.open(title, items, { hint: hint }) }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf186"; title: "Night mode"
                        UiRow {
                            theme: app.theme; title: "Warmer colors in the evening"
                            Toggle { theme: app.theme; on: app.st.night; onToggled: app.act(["toggle-night"]) }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf0b2"; title: "Stretched resolution for games"
                        subtitle: "Add this to the game's Steam launch options:  krmv-stretch %command%"
                        UiRow {
                            theme: app.theme; title: "Stretch"
                            Toggle { theme: app.theme; on: app.st.stretch.enabled; onToggled: app.act(["stretch", "enabled", app.st.stretch.enabled ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Method"
                            subtitle: app.st.stretch.method === "gamescope" ? "Steam overlay works, frame rate may be limited" : "Fastest, no Steam overlay"
                            UiSegment {
                                theme: app.theme; current: app.st.stretch.method
                                options: [ { label: "Native Wayland", value: "wayland" }, { label: "gamescope", value: "gamescope" } ]
                                onPicked: v => app.act(["stretch", "method", v])
                            }
                        }
                        UiRow {
                            visible: app.st.stretch.method === "gamescope"
                            theme: app.theme; title: "Game resolution"
                            UiSegment {
                                theme: app.theme; current: app.st.stretch.width + "x" + app.st.stretch.height
                                options: [ { label: "1024x768", value: "1024x768" }, { label: "1280x960", value: "1280x960" },
                                           { label: "1440x1080", value: "1440x1080" }, { label: "1600x1200", value: "1600x1200" } ]
                                onPicked: v => app.act(["stretch", "size", v])
                            }
                        }
                        UiButton { theme: app.theme; icon: "\uf0c5"; text: "Copy the Steam launch option"; onClicked: app.act(["stretch", "copy"]) }
                    }
                } }

                // =================================================== APPEARANCE
                PageLoader { no: 1; sourceComponent: ColumnLayout {
                    spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\udb80\udfd8"; title: "Colours"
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
                        UiRow {
                            theme: app.theme; title: "Transparency"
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
                            subtitle: app.st.appearance.transparency ? "" : "Needs transparency"
                            Toggle { theme: app.theme; on: app.st.appearance.blur
                                     onToggled: app.act(["appearance", "set", "blur", app.st.appearance.blur ? "off" : "on"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf0d0"; title: "Animations"
                        Repeater {
                            model: [
                                { key: "preset", title: "Preset", options: [ ["Off", "off"], ["Snappy", "snappy"], ["Sharp", "sharp"], ["Classic", "classic"], ["Calm", "calm"],
                                                                             ["Smooth", "smooth"], ["Fluid", "fluid"], ["Spring", "spring"], ["Playful", "playful"] ] },
                                { key: "speed", title: "Speed", options: [ ["Slow", "slow"], ["Normal", "normal"], ["Fast", "fast"] ] },
                                { key: "window", title: "Windows", options: [ ["Auto", "auto"], ["Pop", "pop"], ["Zoom", "zoom"], ["Slide", "slide"], ["Rise", "rise"], ["Drop", "drop"], ["Gnome", "gnome"], ["Fade", "fade"] ] },
                                { key: "workspace", title: "Workspaces", options: [ ["Auto", "auto"], ["Slide", "slide"], ["Vertical", "vertical"], ["Fade", "fade"], ["Slide + fade", "slidefade"], ["Vertical + fade", "vertfade"] ] },
                                { key: "popup", title: "Popups and panels", options: [ ["Grow", "grow"], ["Zoom", "zoom"], ["Slide", "slide"], ["Fade", "fade"], ["None", "none"] ] },
                                { key: "blink", title: "Terminal cursor", options: [ ["Still", "off"], ["Blink", "blink"], ["Smooth blink", "smooth"] ] },
                                { key: "trail", title: "Terminal cursor trail", options: [ ["Off", "off"], ["Short", "short"], ["Long", "long"] ] },
                                { key: "glide", title: "Terminal scrolling", options: [ ["Plain", "off"], ["Gliding", "on"] ] }
                            ]
                            delegate: UiRow {
                                id: animRow
                                required property var modelData
                                visible: modelData.key === "preset" || app.st.animations.preset !== "off"
                                theme: app.theme; title: modelData.title
                                UiSegment {
                                    theme: app.theme; current: app.st.animations[animRow.modelData.key]
                                    options: animRow.modelData.options.map(o => ({ label: o[0], value: o[1] }))
                                    onPicked: v => { app.act(["animations", animRow.modelData.key, v]); app.animPicked(animRow.modelData.key, v) }
                                }
                            }
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf031"; title: "Fonts"
                        UiRow {
                            theme: app.theme; title: "Desktop font"
                            subtitle: app.st.appearance.font
                            UiButton {
                                theme: app.theme; text: "Change"; onClicked: app.pickFont("desktop")
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Terminal font"
                            subtitle: app.st.appearance.termFont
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
                            text: "If icons look wrong, pick a font that ends in Nerd Font."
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
                        Flow {                                       // the ones that belong to this desktop, with a picture
                            Layout.fillWidth: true; spacing: 10
                            Repeater {
                                model: ["krmv-glass", "krmv-ink", "krmv-black"].map(id => app.cursors.find(c => c.id === id)).filter(c => c)
                                delegate: Rectangle {
                                    id: cur
                                    required property var modelData
                                    readonly property bool on: app.st.appearance.cursor === modelData.id
                                    width: 150; height: 96
                                    color: curArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04)
                                    border.width: on ? 2 : 1; border.color: on ? app.theme.icon : Qt.rgba(1, 1, 1, 0.12)
                                    Image { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
                                            source: "file://" + Quickshell.env("HOME") + "/.config/hypr/theme/cursors/" + cur.modelData.id + ".png" }
                                    Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 }
                                           text: cur.modelData.name.replace("krmv ", ""); color: cur.on ? app.theme.icon : app.theme.fg
                                           font.family: app.theme.font; font.pixelSize: app.theme.size - 1 }
                                    MouseArea { id: curArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: app.act(["appearance", "set", "cursor", cur.modelData.id]) }
                                }
                            }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 8
                            Repeater {
                                model: app.cursors.filter(c => c.id.indexOf("krmv-") !== 0)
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
                            text: app.cursors.length <= 1 ? "Only the built-in cursor is installed. More: yay -S bibata-cursor-theme-bin (or run the setup installer again). Apps that are already open may keep the old cursor until you restart them."
                                                          : "Open apps change after a restart"
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                } }

                // =================================================== NETWORK
                PageLoader { no: 2; sourceComponent: ColumnLayout {
                    spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\uf072"; title: "Airplane mode"
                        UiRow {
                            theme: app.theme; title: "Airplane mode"
                            Toggle { theme: app.theme; on: app.st.airplane === true
                                     onToggled: { app.act(["airplane", app.st.airplane ? "off" : "on"]); wifiReload.restart() } }
                        }
                    }

                    WifiCard {
                        theme: app.theme
                        radio: app.st.wifiRadio !== false
                        list: app.wifiList
                        scanning: app.scanning
                        joining: app.joiningSsid
                        msg: app.joinMsg
                        msgSsid: app.joinMsgSsid
                        needPassword: app.joinNeedPw
                        onJoinRequested: (ssid, pass) => app.joinWifi(ssid, pass)
                        onPowerRequested: on => app.wifiAct(["power", on ? "on" : "off"])
                        onDownRequested: uuid => app.wifiAct(["down", uuid])
                        onForgetRequested: uuid => app.wifiAct(["forget", uuid])
                        onAutoRequested: (uuid, on) => app.wifiAct(["auto", uuid, on ? "yes" : "no"])
                        onScanRequested: app.loadWifi(true)
                        UiRow {
                            theme: app.theme; title: "Wi-Fi problem?"
                            subtitle: app.wifiReport !== "" ? "Saved: " + app.wifiReport + ""
                                      : "Collects logs into one file"
                            UiButton { theme: app.theme; kind: "ghost"; text: "Save a report"
                                       onClicked: app.callApi(["wifi", "diagnose"], t => app.wifiReport = t.trim()) }
                        }
                    }

                    HotspotCard {
                        theme: app.theme
                        st: app.st.hotspot || ({ possible: false, on: false, name: "", password: "" })
                        busy: hotProc.running
                        msg: app.hotMsg; good: app.hotOk
                        onAsk: args => { app.hotMsg = ""; hotProc.command = ["sh", app.api, "hotspot"].concat(args); hotProc.running = true }
                    }

                    VpnCard {
                        theme: app.theme
                        vpns: app.st.vpns || []
                        busy: slowProc.card === "vpn" ? app.slowKey : ""
                        msg: app.slowMsgs.vpn || ""
                        onActRequested: args => app.act(args)
                        onSlowRequested: (args, key) => app.slow(args, key)
                        onAddRequested: app.addVpn()
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf023"; title: "Private DNS"
                        subtitle: "DNS over TLS for the whole system"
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
                            text: app.dnsBusy !== "" ? "Switching. This can take half a minute."
                                  : app.dnsMsg !== "" ? app.dnsMsg
                                  : app.st.dnsOn ? "Using " + (app.st.dnsHost !== "" ? app.st.dnsHost : "a custom server") 
                                  : "Off"
                            color: (app.dnsBusy === "" && app.dnsMsg !== "") ? (app.dnsOk ? (app.dnsWarn ? "#e0af68" : app.theme.icon) : app.theme.red) : app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }

                    UiCard {
                        visible: app.st.netMerge.installed === true
                        theme: app.theme
                        icon: "\uf0ec"; title: "Net-merge"
                        subtitle: "Combines two internet connections, for example Wi-Fi and USB tethering"
                        UiRow {
                            theme: app.theme; title: "Merge my connections"
                            subtitle: app.st.netMerge.running ? "Running" : "Off"
                            Toggle { theme: app.theme; on: app.st.netMerge.running === true
                                     onToggled: app.act(["netmerge", app.st.netMerge.running ? "stop" : "start"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Start it when I log in"
                            Toggle { theme: app.theme; on: app.st.netMerge.autostart === true
                                     onToggled: app.act(["netmerge", "autostart", app.st.netMerge.autostart ? "off" : "on"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Version " + (app.st.netMerge.version || "?")
                            subtitle: app.nmBusy === "update" ? "Downloading and installing... (it asks for your password once)"
                                      : app.nmBusy === "check" ? "Asking GitHub for the newest version..."
                                      : app.nmMsg !== "" ? app.nmMsg
                                      : app.st.netMerge.update ? "Version " + app.st.netMerge.latest + " is out. Updating fixes bugs (older versions could stop working or use a lot of memory)."
                                      : app.st.netMerge.latest ? "Up to date (newest: " + app.st.netMerge.latest + ")." : "Checked for updates a minute after you log in."
                            UiButton { theme: app.theme; kind: app.st.netMerge.update ? "primary" : "ghost"
                                       text: app.nmBusy === "update" ? "Updating..." : app.nmBusy === "check" ? "Checking..." : (app.st.netMerge.update ? "Update" : "Check for an update")
                                       active: app.nmBusy === ""
                                       onClicked: app.updateNetMerge() }
                        }
                        UiButton { theme: app.theme; text: "Show which connections it uses"; active: app.st.netMerge.running === true
                                   onClicked: app.act(["open", "netmerge"]) }
                    }
                } }

                // =================================================== SOUND
                PageLoader { no: 3; sourceComponent: ColumnLayout {
                    spacing: 16
                    SoundMixer {
                        theme: app.theme
                        sound: app.st.sound
                        onActRequested: args => app.act(args)
                        onProfilePickRequested: card => app.pickProfile(card)
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf028"; title: "Laptop speakers too quiet?"
                        subtitle: "Raises the hidden hardware levels to 100%"
                        RowLayout {
                            spacing: 8
                            UiButton { theme: app.theme; kind: "primary"; icon: "\uf028"; text: "Raise all levels to 100%"; onClicked: app.act(["audio", "boost"]) }
                            UiButton { theme: app.theme; text: "Copy audio diagnostics"; onClicked: app.act(["audio", "diagnostics"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf1e6"; title: "Plug sounds"
                        UiRow {
                            theme: app.theme; title: "Plug sounds"
                            subtitle: (app.st.plug.themeOk || app.st.plug.style === "custom") ? "" : "The sound theme is missing: run the setup installer again."
                            Toggle { theme: app.theme; on: app.st.plug.enabled
                                     onToggled: app.act(["plug", "set", "enabled", app.st.plug.enabled ? "0" : "1"]) }
                        }
                        UiRow {
                            visible: app.hasBattery
                            theme: app.theme; title: "Charger"
                            UiButton { theme: app.theme; text: "Hear it"; onClicked: app.act(["plug", "test", "power"]) }
                            Toggle { theme: app.theme; on: app.st.plug.power
                                     onToggled: app.act(["plug", "set", "power", app.st.plug.power ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "USB devices"
                            UiButton { theme: app.theme; text: "Hear it"; onClicked: app.act(["plug", "test", "usb"]) }
                            Toggle { theme: app.theme; on: app.st.plug.usb
                                     onToggled: app.act(["plug", "set", "usb", app.st.plug.usb ? "0" : "1"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Sound"
                            subtitle: app.st.plug.style === "classic" ? ""
                                      : app.st.plug.style === "device" ? "One device sound for everything."
                                      : app.st.plug.style === "soft" ? "Two quiet pops."
                                      : ""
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
                            subtitle: app.st.plug.customOk ? "Found plug and unplug files." : "Needs plug.ogg and unplug.ogg in the folder"
                            UiButton { theme: app.theme; text: "Open the folder"; onClicked: app.act(["open", "plug-sounds"]) }
                        }
                    }
                } }

                // =================================================== INPUT
                PageLoader { no: 4; sourceComponent: ColumnLayout {
                    spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf245"; title: "Mouse"
                        UiRow {
                            theme: app.theme; title: "Pointer speed"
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
                            theme: app.theme; title: "Natural scrolling"
                            Toggle { theme: app.theme; on: app.st.input.mouseNatural; onToggled: app.act(["input", "set", "mouse_natural", app.st.input.mouseNatural ? "false" : "true"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Left-handed"
                            Toggle { theme: app.theme; on: app.st.input.leftHanded; onToggled: app.act(["input", "set", "left_handed", app.st.input.leftHanded ? "false" : "true"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Mouse for games"
                            subtitle: "No acceleration"
                            Toggle { theme: app.theme; on: app.st.mouse; onToggled: app.act(["toggle-mouse"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf0c8"; title: "Touchpad"
                        UiRow {
                            theme: app.theme; title: "Natural scrolling"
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
                            text: "Click a layout to remove it. ALT + SHIFT switches."
                            color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                } }

                // =================================================== WIDGETS
                PageLoader { no: 5; sourceComponent: ColumnLayout {
                    spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf009"; title: "On the desktop and in the bar"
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
                        UiRow {
                            theme: app.theme; title: "Show the day"
                            Toggle { theme: app.theme; on: app.widgetOpts.clockDay !== false; onToggled: app.optionChanged("clockDay", !(app.widgetOpts.clockDay !== false)) }
                        }
                        UiRow {
                            theme: app.theme; title: "Show the date"
                            Toggle { theme: app.theme; on: app.widgetOpts.clockDate !== false; onToggled: app.optionChanged("clockDate", !(app.widgetOpts.clockDate !== false)) }
                        }
                        UiRow {
                            theme: app.theme; title: "24-hour time"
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
                } }

                // =================================================== PRIVACY
                PageLoader { no: 6; sourceComponent: ColumnLayout {
                    spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf0ea"; title: "Clipboard history"
                        subtitle: "SUPER + V. Copied passwords are remembered too."
                        UiRow {
                            theme: app.theme; title: "Remember what I copy"
                            subtitle: app.st.clipboard.on ? app.st.clipboard.count + " items" : "Off"
                            Toggle { theme: app.theme; on: app.st.clipboard.on; onToggled: app.act(["clipboard", app.st.clipboard.on ? "off" : "on"]) }
                        }
                        UiButton { theme: app.theme; kind: "danger"; icon: "\uf1f8"; text: "Clear the history now"
                                   active: app.st.clipboard.count > 0; onClicked: app.act(["clipboard", "clear"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf030"; title: "Camera"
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
                            text: "Only Flatpak apps can be blocked one by one."
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 3
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf124"; title: "Location"
                        UiRow {
                            theme: app.theme; title: "Location services"
                            subtitle: app.st.locState === "missing" ? "GeoClue is not installed. Run the setup installer again (package: geoclue)."
                                      : app.st.locState === "off" ? "Off: no app can find out where you are."
                                      : "Only the apps allowed below"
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
                } }

                // =================================================== APPS
                PageLoader { no: 7; sourceComponent: ColumnLayout {
                    spacing: 16

                    UiCard {
                        theme: app.theme
                        icon: "\uf00a"; title: "Default apps"
                        Text {
                            visible: app.appRoles.length === 0
                            text: "Loading..."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.appRoles
                            delegate: ColumnLayout {
                                id: role
                                required property var modelData
                                required property int index
                                readonly property bool open: app.openRole === modelData.id
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    visible: role.index === 0 || app.appRoles[role.index - 1].group !== role.modelData.group
                                    Layout.topMargin: role.index === 0 ? 0 : 10
                                    text: role.modelData.group; color: app.theme.icon
                                    font.family: app.theme.font; font.pixelSize: app.theme.size - 1; font.bold: true
                                }
                                UiRow {
                                    theme: app.theme; title: role.modelData.label
                                    subtitle: role.modelData.also !== "" ? "Some types: " + role.modelData.also : role.modelData.types
                                    AppChoice { theme: app.theme; name: role.modelData.current; icon: role.modelData.icon
                                                onClicked: app.chooseApp("role:" + role.modelData.id, role.modelData.label, role.modelData.rec, role.modelData.file) }
                                    UiButton { theme: app.theme; text: "Types"; kind: role.open ? "primary" : "secondary"
                                               opacity: role.modelData.types !== "" ? 1 : 0; enabled: opacity > 0
                                               onClicked: { if (role.open) app.openRole = ""; else { app.roleTypes = []; app.showTypes(role.modelData.id) } } }
                                }
                                Repeater {                                  // the types of this role, each can have its own app
                                    model: role.open ? app.roleTypes : []
                                    delegate: UiRow {
                                        id: typeRow
                                        required property var modelData
                                        Layout.leftMargin: 18
                                        theme: app.theme; title: typeRow.modelData.ext; subtitle: typeRow.modelData.desc
                                        AppChoice { theme: app.theme; name: typeRow.modelData.current; icon: typeRow.modelData.icon; onClicked: app.pickMime(typeRow.modelData) }
                                    }
                                }
                            }
                        }
                        RowLayout {
                            spacing: 10
                            UiButton { theme: app.theme; text: "Use one app for everything it opens..."
                                       onClicked: { app.pickKind = "use"; picker.open("Use for everything it opens", app.appList.filter(a => !a.hidden).map(a => ({ label: a.name, value: a.file, icon: a.icon })), { hint: "" }) } }
                            UiButton { theme: app.theme; icon: "\uf0e2"; text: "Recommended apps"; onClicked: app.callApi(["apps", "reset"], t => { app.takeApps(t); app.appsMsg = "Back to the recommended apps." }) }
                        }
                        Text {
                            visible: text !== ""
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.appsMsg; color: app.theme.icon
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf17b"; title: "Android apps"
                        subtitle: "Experimental: simple apps work best"
                        Repeater {
                            model: app.android.apps
                            delegate: UiRow {
                                id: droid
                                required property var modelData
                                theme: app.theme; title: droid.modelData.name; subtitle: droid.modelData.pkg
                                RowLayout {
                                    spacing: 8
                                    UiButton { theme: app.theme; visible: app.android.ready; text: "Open"
                                               onClicked: Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/android.sh", "run", droid.modelData.pkg]) }
                                    UiButton { theme: app.theme; text: "Remove"; onClicked: app.slow(["android", "remove", droid.modelData.pkg], "remove") }
                                }
                            }
                        }
                        UiButton { theme: app.theme; visible: !app.android.ready; icon: "\uf019"; text: "Set up"; onClicked: app.act(["android", "setup"]) }
                        UiButton { theme: app.theme; visible: app.android.ready; icon: "\uf067"; text: "Add an .apk file..."; onClicked: app.addAndroid() }
                        Text {
                            visible: text !== ""
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.slowMsgs.android || ""; color: app.theme.icon
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf15b"; title: "By file type"
                        UiInput {
                            id: mimeFilter; theme: app.theme; Layout.fillWidth: true
                            placeholder: "Search, e.g. docx, xlsx, pdf, mkv, png"
                            onTextChanged: mimeDebounce.restart()
                        }
                        Timer { id: mimeDebounce; interval: 300; onTriggered: app.searchMimes(mimeFilter.text) }
                        Connections { target: app; function onMimeChanged() { app.searchMimes(mimeFilter.text) } }
                        Repeater {
                            model: app.mimeResults
                            delegate: UiRow {
                                id: mrow
                                required property var modelData
                                theme: app.theme; title: mrow.modelData.ext !== "" ? mrow.modelData.ext : mrow.modelData.mime; subtitle: mrow.modelData.desc
                                AppChoice { theme: app.theme; name: mrow.modelData.current; icon: mrow.modelData.icon; onClicked: app.pickMime(mrow.modelData) }
                            }
                        }
                        Text {
                            visible: mimeFilter.text.trim() !== "" && app.mimeResults.length === 0
                            text: "No file type matches."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 2
                        }
                    }
                } }

                // =================================================== SHORTCUTS
                PageLoader { no: 8; sourceComponent: ColumnLayout {
                    spacing: 16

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
                } }

                // =================================================== DEVICES (page 10: phone + USB drives)
                PageLoader { no: 10; sourceComponent: ColumnLayout {
                    spacing: 16

                    BluetoothCard {
                        theme: app.theme
                        bt: app.st.bt
                        busy: slowProc.card === "bt" ? app.slowKey : ""
                        msg: app.slowMsgs.bt || ""
                        onActRequested: args => app.act(args)
                        onSlowRequested: (args, key) => app.slow(args, key)
                    }

                    UiCard {
                        theme: app.theme
                        icon: "\uf10b"; title: "Phone"
                        subtitle: "Unlock the phone and choose File transfer."
                        UiRow {
                            theme: app.theme; title: "Mount phones automatically"
                            subtitle: app.st.phone.tool ? "" : "jmtpfs is missing: run the setup installer again."
                            Toggle { theme: app.theme; on: app.st.phone.auto; onToggled: app.act(["phone", "toggle"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Folder"
                            subtitle: app.st.phone.dir === "/home/Phone" ? ""
                                                                         : ""
                            UiSegment {
                                theme: app.theme; current: app.st.phone.dir === "/home/Phone" ? "system" : "home"
                                options: [ { label: "/home/Phone", value: "system" }, { label: "~/Phone", value: "home" } ]
                                onPicked: v => app.act(["phone", "setdir", v])
                            }
                        }
                        UiRow {
                            theme: app.theme
                            title: (app.st.phone.list || []).length === 0 ? "No phone mounted"
                                   : (app.st.phone.list.length === 1 ? "1 phone is mounted" : app.st.phone.list.length + " phones are mounted")
                            subtitle: (app.st.phone.list || []).length === 0 ? ""
                                      : ""
                            UiButton { theme: app.theme; text: "Mount now"; onClicked: app.act(["phone", "mount"]) }
                            UiButton { theme: app.theme; text: "Unmount all"; kind: "danger"; visible: (app.st.phone.list || []).length > 1
                                       onClicked: app.act(["phone", "umount"]) }
                        }
                        Repeater {
                            model: app.st.phone.list || []
                            delegate: Rectangle {
                                id: prow
                                required property var modelData
                                Layout.fillWidth: true; implicitHeight: 54
                                color: Qt.rgba(1, 1, 1, 0.03)
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                    spacing: 10
                                    Text { text: "\uf10b"; color: app.theme.icon; font.family: app.theme.font; font.pixelSize: app.theme.size + 2 }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: prow.modelData.name; color: app.theme.bright
                                               font.family: app.theme.font; font.pixelSize: app.theme.size }
                                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: prow.modelData.folder; color: app.theme.icon
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 3 }
                                    }
                                    UiButton { theme: app.theme; text: "Open"; onClicked: app.act(["open", "phone", prow.modelData.folder]) }
                                    UiButton { theme: app.theme; kind: "danger"; text: "Unmount"; onClicked: app.act(["phone", "umount", prow.modelData.folder]) }
                                }
                            }
                        }
                        UiButton { theme: app.theme; kind: "ghost"; text: "It does not work: copy diagnostics"; onClicked: app.act(["phone", "diagnose"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf1d8"; title: "Send files over Wi-Fi"
                        subtitle: "To and from any phone, without a cable or an app"
                        UiButton { theme: app.theme; kind: "primary"; icon: "\uf029"; text: "Open"; onClicked: app.act(["open", "phone-share"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf287"; title: "USB drives"
                        subtitle: "Unmount a drive before you pull it out."
                        Text {
                            visible: !app.st.usb.helper
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: "The USB helper is missing: run the setup installer again (bash install.sh)."; color: app.theme.red
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        UiRow {
                            theme: app.theme; title: "Mount USB drives automatically"
                            Toggle { theme: app.theme; on: app.st.usb.auto; onToggled: app.act(["usb", "auto", app.st.usb.auto ? "off" : "on"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "Folder"
                            subtitle: app.st.usb.dir === "home" ? "Shortcut to /home/Usb"
                                                               : ""
                            UiSegment {
                                theme: app.theme; current: app.st.usb.dir
                                options: [ { label: "/home/Usb", value: "system" }, { label: "~/Usb", value: "home" } ]
                                onPicked: v => app.act(["usb", "setdir", v])
                            }
                        }
                        Text {
                            visible: app.st.usb.drives.length === 0
                            text: "No USB drive is plugged in."; color: app.theme.dim
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                        Repeater {
                            model: app.st.usb.drives
                            delegate: Rectangle {
                                id: urow
                                required property var modelData
                                Layout.fillWidth: true; implicitHeight: 54
                                color: Qt.rgba(1, 1, 1, 0.03)
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                                    spacing: 10
                                    Text { text: "\uf287"; color: urow.modelData.mounted ? app.theme.icon : app.theme.dim
                                           font.family: app.theme.font; font.pixelSize: app.theme.size + 2 }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { Layout.fillWidth: true; elide: Text.ElideRight; color: app.theme.bright
                                               text: (urow.modelData.label || urow.modelData.model || "USB drive") + "   " + urow.modelData.size
                                               font.family: app.theme.font; font.pixelSize: app.theme.size }
                                        Text { Layout.fillWidth: true; elide: Text.ElideRight
                                               text: urow.modelData.mounted ? urow.modelData.folder : "Not mounted  \u00b7  " + urow.modelData.fs + "  \u00b7  " + urow.modelData.dev
                                               color: urow.modelData.mounted ? app.theme.icon : app.theme.dim
                                               font.family: app.theme.font; font.pixelSize: app.theme.size - 3 }
                                    }
                                    UiButton { visible: !urow.modelData.mounted; theme: app.theme; kind: "primary"; text: "Mount"
                                               active: app.st.usb.helper; onClicked: app.act(["usb", "mount", urow.modelData.dev]) }
                                    UiButton { visible: urow.modelData.mounted; theme: app.theme; text: "Open"
                                               onClicked: app.act(["open", "usb", urow.modelData.folder]) }
                                    UiButton { visible: urow.modelData.mounted; theme: app.theme; kind: "danger"; text: "Unmount"
                                               onClicked: app.act(["usb", "umount", urow.modelData.dev]) }
                                }
                            }
                        }
                    }
                } }

                // =================================================== NOTIFICATIONS (page 11)
                PageLoader { no: 11; sourceComponent: ColumnLayout {
                    spacing: 16
                    UiCard {
                        theme: app.theme
                        icon: "\uf0f3"; title: "Notifications"
                        UiRow {
                            theme: app.theme; title: "Do not disturb"
                            subtitle: "Urgent ones still show"
                            Toggle { theme: app.theme; on: app.st.notify.dnd; onToggled: app.act(["notify", "set", "dnd", app.st.notify.dnd ? "off" : "on"]) }
                        }
                        UiRow {
                            theme: app.theme; title: "How long a popup stays"
                            UiSegment {
                                theme: app.theme; current: app.st.notify.seconds
                                options: [ { label: "5 s", value: 5 }, { label: "10 s", value: 10 }, { label: "20 s", value: 20 }, { label: "30 s", value: 30 }, { label: "Until I close it", value: 0 } ]
                                onPicked: v => app.act(["notify", "set", "seconds", String(v)])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Where they appear"
                            UiSegment {
                                theme: app.theme; current: app.st.notify.position
                                options: [ { label: "Top right", value: "top-right" }, { label: "Top left", value: "top-left" },
                                           { label: "Bottom right", value: "bottom-right" }, { label: "Bottom left", value: "bottom-left" } ]
                                onPicked: v => app.act(["notify", "set", "position", v])
                            }
                        }
                        UiRow {
                            theme: app.theme; title: "Sound"
                            Toggle { theme: app.theme; on: app.st.notify.sound; onToggled: app.act(["notify", "set", "sound", app.st.notify.sound ? "off" : "on"]) }
                        }
                        UiButton { theme: app.theme; text: "Send a test notification"; onClicked: app.act(["notify", "test"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf00a"; title: "Apps"
                        subtitle: app.st.notify.apps.length === 0 ? "Apps appear here after they send their first notification."
                                  : ""
                        Repeater {
                            model: app.st.notify.apps
                            delegate: UiRow {
                                id: nrow2
                                required property var modelData
                                readonly property bool muted: app.st.notify.muted.indexOf(modelData) >= 0
                                theme: app.theme; title: modelData; subtitle: muted ? "Hidden" : "Shown"
                                Toggle { theme: app.theme; on: !nrow2.muted; onToggled: app.act(["notify", nrow2.muted ? "unmute" : "mute", nrow2.modelData]) }
                            }
                        }
                    }
                } }

                // =================================================== SYSTEM
                PageLoader { no: 9; sourceComponent: ColumnLayout {
                    spacing: 16
                    UiCard {
                        visible: app.powerModes
                        theme: app.theme
                        icon: "\uf0e7"; title: "Power mode"
                        UiRow { theme: app.theme; title: "Mode"; PowerModes { theme: app.theme } }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf11b"; title: "Game mode"
                        subtitle: "SUPER + SHIFT + G"
                        UiRow {
                            theme: app.theme; title: "No animations, blur or notifications"
                            Toggle { theme: app.theme; on: app.gameMode; onToggled: app.gameModePicked(!app.gameMode) }
                        }
                        UiRow {
                            theme: app.theme; title: "Show FPS and temperatures in games"
                            subtitle: "Vulkan and Windows games, started after you switch this on"
                            Toggle { theme: app.theme; on: app.st.hud !== false; onToggled: app.act(["hud", app.st.hud !== false ? "off" : "on"]) }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf011"; title: "Screen off and sleep"
                        subtitle: "A playing video keeps the screen on."
                        UiRow {
                            theme: app.theme; title: "Keep awake"
                            Toggle { theme: app.theme; on: app.keepAwake; onToggled: app.keepAwakePicked(!app.keepAwake) }
                        }
                        Repeater {
                            model: [ { key: "screen", title: "Turn the screen off after", sub: "" },
                                     { key: "lock", title: "Lock after", sub: "" },
                                     { key: "sleep", title: "Sleep after", sub: "" } ]
                            delegate: UiRow {
                                id: prow2
                                required property var modelData
                                theme: app.theme; title: modelData.title; subtitle: modelData.sub
                                UiSegment {
                                    theme: app.theme; current: app.st.power[prow2.modelData.key]
                                    options: [ { label: "Never", value: 0 }, { label: "1 min", value: 60 }, { label: "5 min", value: 300 }, { label: "10 min", value: 600 },
                                               { label: "15 min", value: 900 }, { label: "30 min", value: 1800 }, { label: "1 h", value: 3600 } ]
                                    onPicked: v => app.act(["power", "set", prow2.modelData.key, String(v)])
                                }
                            }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf023"; title: "Password dialog"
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
                        visible: app.hasBattery
                        theme: app.theme
                        icon: "\uf240"; title: "Battery"
                        UiRow {
                            theme: app.theme; title: "Low battery warnings"
                            subtitle: "At 20%, 10% and 5%"
                            Toggle { theme: app.theme; on: app.st.batteryWarn; onToggled: app.act(["battery-warn", "toggle"]) }
                        }
                        UiRow {
                            visible: app.st.charge !== undefined
                            theme: app.theme; title: "Stop charging at"
                            subtitle: app.st.charge && app.st.charge.supported ? "80% makes the battery last longer over the years" : "Not offered by this laptop's driver. Some have it in the BIOS."
                            UiSegment {
                                visible: app.st.charge !== undefined && app.st.charge.supported
                                theme: app.theme; current: app.st.charge ? app.st.charge.limit : 100
                                options: [ { label: "60%", value: 60 }, { label: "80%", value: 80 }, { label: "100%", value: 100 } ]
                                onPicked: v => app.act(["charge", String(v)])
                            }
                        }
                        UiButton { theme: app.theme; text: "Show me the three warnings (20%, 10%, 5%)"; onClicked: app.act(["battery-warn", "test"]) }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf019"; title: "Updates"
                        UiRow {
                            theme: app.theme; title: "Show in the bar"
                            Toggle { theme: app.theme; on: app.showUpdates; onToggled: app.showUpdatesPicked(!app.showUpdates) }
                        }
                        UiButton { theme: app.theme; icon: "\uf019"; text: app.updateCount > 0 ? "Install " + app.updateCount + (app.updateCount === 1 ? " update" : " updates") : "Update now"; onClicked: app.updateRequested() }
                        UiRow {
                            id: undoRow
                            readonly property var last: app.st.lastUpdate || ({ date: "", count: 0 })
                            theme: app.theme; title: "Undo the last update"
                            subtitle: last.count > 0 ? last.date + ", " + last.count + (last.count === 1 ? " package" : " packages") + ". Your files stay as they are." : "Nothing to undo"
                            UiButton { theme: app.theme; icon: "\uf0e2"; text: "Undo..."; active: undoRow.last.count > 0; onClicked: app.undoUpdateRequested() }
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf0c7"; title: "Backup"
                        subtitle: "Everything you changed in Settings, without passwords"
                        RowLayout {
                            spacing: 10
                            UiButton { theme: app.theme; icon: "\uf0c7"; text: "Save to a file"; active: slowProc.card !== "backup" || app.slowKey === ""; onClicked: app.slow(["backup", "export"], "export") }
                            UiButton { theme: app.theme; icon: "\uf0e2"; text: "Restore..."; onClicked: app.restoreBackup() }
                        }
                        Text {
                            visible: text !== ""
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: app.slowMsgs.backup || ""; color: app.theme.icon
                            font.family: app.theme.font; font.pixelSize: app.theme.size - 1
                        }
                    }
                    UiCard {
                        theme: app.theme
                        icon: "\uf1f8"; title: "Free up disk space"
                        subtitle: "Package cache, old logs and leftovers"
                        UiButton { theme: app.theme; icon: "\uf1f8"; text: "Clean up the system"; onClicked: app.act(["open", "cleanup"]) }
                    }
                    UiButton { theme: app.theme; kind: "ghost"; text: "Show the welcome window again"; onClicked: app.act(["open", "welcome"]) }
                } }
            }
        }
    }

    PickerDialog {
        id: picker
        theme: app.theme
        onPicked: value => app.picked(value)
    }
}
