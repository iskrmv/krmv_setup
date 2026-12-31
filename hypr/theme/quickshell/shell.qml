// ~/.config/hypr/theme/quickshell/shell.qml
// Other files: Reveal (the one open / close effect), SmoothSize, Workspaces, Chip, Slider, RamIcon, Clock, Toggle, TrayMenu, NetPanel, BtPanel, PowerMenu, Osd, MediaWidget, MarqueeText, ClockFace, DesktopClock, WidgetMover, ClockEngine, ClockPanel, AlarmRing, PanelButton, Notifications, NotificationCard, NetSpeedWidget, MediaOutputWidget, MediaControls, MediaExtras (.qml) - must live in this same folder
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import Quickshell.Widgets

ShellRoot {
    id: root

    // ---- Theme (Tokyo Night) ----
    // ---- colours and glass: Settings > Appearance. Read when the shell starts, changed live by Settings. ----
    Palettes { id: pal }
    property string paletteId: "tokyo-night"
    property string accent: ""              // "#rrggbb", or "" = the palette's own accent
    property bool glassOn: true             // the windows are a little see-through (off = solid)
    property real glassAlpha: 0.92          // subtle 0.92, light 0.85, medium 0.75
    readonly property var theme: {
        const p = pal.presets[paletteId] || pal.presets["tokyo-night"]
        const a = accent !== "" ? accent : p.icon
        return ({
            bg: p.bg, fg: p.fg, muted: p.muted, cyan: a,
            bright: p.bright, purple: p.purple, red: p.red, yellow: p.yellow, blue: p.blue,
            dim: p.dim,            // secondary text
            icon: a,               // ONE color for ALL icons (off state: muted, problem: red)
            surface: Qt.alpha(p.bg, glassOn && !gameMode ? glassAlpha : 1),     // the background of windows, panels and popups (a little see-through)
            font: root.fontFamily, size: 14,
            motion: root.anims.preset !== "off" && !gameMode,          // false = no opening / closing effects
            popups: root.anims.popup || "grow",                        // how panels and popups appear (Reveal.qml)
            pace: ({ slow: 1.6, fast: 0.65 })[root.anims.speed] || 1,
            naturalScroll: false,   // keep false: Hyprland already handles scroll direction (the sliders detect a trackpad themselves)
            trayHide: ["nm-applet", "networkmanager", "nm-tray", "blueman", "omen-control"]  // tray apps to hide (matched against id or title)
        })
    }
    function applyConfig(c) {               // c = what appearance.sh get prints
        if (c.font) fontFamily = c.font
        if (c.palette) paletteId = c.palette
        accent = c.accent || ""
        glassOn = c.transparency !== false
        glassAlpha = ({ subtle: 0.92, light: 0.85, medium: 0.75 })[c.glass] || 0.92
    }

    property string fontFamily: "JetBrainsMono Nerd Font"
    Timer { id: previewTimer; interval: 250; onTriggered: osd.showMessage("\uf0d0", "Animations", "This is how popups open now") }
    property var anims: ({})                // Settings > Appearance > Animations: preset, speed, popup (the windows' part is in conf/animations.lua)
    Process {
        running: true
        command: ["sh", "-c", "cat \"$HOME/.local/state/krmv-setup/animations.conf\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { const a = {}; for (const l of text.split("\n")) { const p = l.split("="); if (p.length === 2) a[p[0]] = p[1] } root.anims = a } }
    }
    Process {
        running: true
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/appearance.sh", "get"]
        stdout: StdioCollector { onStreamFinished: { try { root.applyConfig(JSON.parse(text)) } catch (e) { console.warn("appearance: " + e) } } }
    }

    // ---- State ----
    property string openPanel: ""          // "", "wifi", "bt", "clock"
    property bool powerOpen: false         // the full-screen power menu
    property string activePopup: ""        // which bar icon owns the hover popup (only one at a time)
    property bool volEngaged: false        // volume icon / popup in use (then no OSD)
    property bool brightEngaged: false
    property bool osdReady: false          // ignore the changes that happen while the bar starts
    property string cpuTip: "CPU\nUsage: measuring...\nLoad: 0.00 0.00 0.00"
    property string memTip: "RAM\nUsed: ...\nFree: ...\nTotal: ..."
    property string diskTip: "Disk (/)\nUsed: ...\nTotal: ...\nUsage: ..."
    property bool cpuHover: false
    property bool memHover: false
    property bool diskHover: false
    readonly property bool statsActive: cpuHover || memHover || diskHover   // stats are sampled ONLY while hovering
    property bool hasBright: false
    property real brightPct: 0             // 0..1
    property real pendingBright: 0
    property bool brightDirty: false
    property bool wifiOn: false
    property string netType: "none"        // "ethernet" | "wifi" | "none"
    property int wifiSignal: 0             // signal strength of the connected Wi-Fi network, 0..100
    // bars lit in the Wi-Fi symbol: 0 = no connection, 1 (weak) ... 4 (strong)
    readonly property int wifiLevel: netType !== "wifi" ? 0 : (wifiSignal >= 75 ? 4 : (wifiSignal >= 50 ? 3 : (wifiSignal >= 25 ? 2 : 1)))
    property bool ethUp: false
    property string wifiName: ""
    property bool btOn: false
    property bool hasBat: false
    property int batPct: 0
    property bool batCharging: false
    property double closedAt: 0
    property string closedName: ""
    property real lastTotal: 0
    property real lastIdle: 0

    // ---- Battery: UPower events (instant). Falls back to slow /sys polling when UPower is not running ----
    readonly property var upDev: UPower.displayDevice
    readonly property bool upOk: upDev !== null && upDev !== undefined && upDev.energyCapacity > 0
    readonly property real upPct: upOk ? Math.max(0, Math.min(100, upDev.energy / upDev.energyCapacity * 100)) : 0
    // UPower states: 1 charging, 2 discharging, 3 empty, 4 fully charged, 5 pending charge, 6 pending discharge
    readonly property int upState: upOk ? Number(upDev.state) : 0
    // A battery exists only in a laptop. The kernel list (scripts/battery.sh) decides: a desktop PC never shows battery items,
    // even when UPower reports something (a UPS, a wireless mouse). UPower is only used for the live numbers.
    readonly property bool hasBatt: hasBat
    readonly property real battPct: upOk ? upPct : batPct
    readonly property bool battCharging: upOk ? (upState === 1 || upState === 4 || upState === 5) : batCharging

    // ---- Low battery warnings at 20%, 10% and 5% (the texts are in scripts/battery.sh) ----
    // Each level is announced once, also after a restart of the bar. A new warning takes the place of the one before, and plugging in
    // the charger takes it away. A level counts again only after the charge has climbed clearly above it: a charger that is too weak
    // makes the battery flip between charging and discharging, and that must not warn again and again.
    // Switch them off in Settings > System > Battery (the file battery-warn-off in the state folder).
    property int warnedLevel: -1                           // -1 = not read yet
    // UPower fills in its numbers one by one: a charge of 0 % that is not "empty" only means "not known yet"
    readonly property bool battKnown: hasBatt && (upOk ? (upPct > 0 || upState === 3) : batPct > 0)
    // on a weak charger the battery can still run empty, so the last levels also count while it is plugged in
    readonly property bool battDraining: upOk ? (upState !== 1 && upState !== 4 && (UPower.onBattery || (upState === 2 && battPct <= 10))) : !batCharging
    function checkBattery() {
        if (!battKnown || warnedLevel < 0) return
        const pct = Math.round(battPct)
        if (warnedLevel < 100 && pct >= warnedLevel + 4) { warnedLevel = 100; battWarn(["forget"]) }
        if (!battDraining) { notifications.closeFrom("Battery"); return }
        const level = pct <= 5 ? 5 : pct <= 10 ? 10 : pct <= 20 ? 20 : 100
        if (level >= warnedLevel) return
        warnedLevel = level
        battWarn(["warn", String(level), String(Math.max(1, pct))])
    }
    function battWarn(args) { Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/battery.sh"].concat(args)) }
    Process {
        running: true
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/battery.sh", "warned"]
        stdout: StdioCollector { onStreamFinished: { root.warnedLevel = parseInt(text) || 100; battSettle.restart() } }
    }
    // the numbers arrive in a burst when the charger is plugged in: look when they have settled
    Timer { id: battSettle; interval: 2000; onTriggered: root.checkBattery() }
    onBattPctChanged: if (!battSettle.running) battSettle.start()
    onBattDrainingChanged: battSettle.restart()
    onBattKnownChanged: battSettle.restart()

    function fmtDur(sec) {
        sec = Math.round(sec)
        if (sec <= 0) return "calculating..."
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60)
        return (h > 0 ? h + " h " : "") + m + " min"
    }
    readonly property string batTip: {
        if (!hasBatt) return ""
        const lines = ["Battery", "Charge: " + Math.round(battPct) + "%"]
        if (!upOk) { lines.push("Status: " + (battCharging ? "Plugged in" : "On battery")); return lines.join("\n") }
        const d = upDev
        const names = { 1: "Charging", 2: "Discharging", 3: "Empty", 4: "Fully charged", 5: "Plugged in, not charging", 6: "On battery" }
        lines.push("Status: " + (names[upState] || "Unknown"))
        if (upState === 1) lines.push("Until full: " + fmtDur(d.timeToFull))
        else if (upState === 2) lines.push("Time left: " + fmtDur(d.timeToEmpty))
        if (Math.abs(d.changeRate) > 0.05) lines.push("Power: " + Math.abs(d.changeRate).toFixed(1) + " W (" + (upState === 1 ? "charging" : "using") + ")")
        if (d.healthSupported) {
            const h = d.healthPercentage <= 1 ? d.healthPercentage * 100 : d.healthPercentage
            lines.push("Health: " + Math.round(h) + "%")
        }
        lines.push("Energy: " + d.energy.toFixed(1) + " / " + d.energyCapacity.toFixed(1) + " Wh")
        return lines.join("\n")
    }

    // ---- Volume: PipeWire events (instant, no polling) ----
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool hasAudio: sink !== null && sink !== undefined && sink.audio !== null && sink.audio !== undefined
    readonly property real volume: hasAudio ? sink.audio.volume : 0
    readonly property bool muted: hasAudio ? sink.audio.muted : false
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    function setVolume(v) { if (hasAudio) sink.audio.volume = Math.max(0, Math.min(1, v)) }
    function toggleMute() { if (hasAudio) sink.audio.muted = !sink.audio.muted }
    // 5% per mouse-wheel notch (120 units); a trackpad sends many small amounts, so it scrolls smoothly
    function scrollDelta(dy) { return (theme.naturalScroll ? -dy : dy) / 120 * 0.05 }
    // Volume / brightness: wheel up OR two fingers up = more, on every device, whatever the touchpad's own natural-scrolling
    // setting is (Settings > Input > Touchpad). This is why the touchpad can use normal scrolling everywhere else and still
    // keep "two fingers up = more" on these controls.
    // A mouse wheel notch is always a multiple of 120 and keeps its direction. Anything else is a touchpad. With natural scrolling
    // on, it reports the opposite sign, so it is flipped; with natural scrolling off the sign already means "up".
    property bool tpNatural: true
    Process {
        running: true
        command: ["sh", "-c", "sed -n 's/^tp_natural=//p' \"$HOME/.local/state/krmv-setup/input.conf\" 2>/dev/null | head -n1"]
        stdout: StdioCollector { onStreamFinished: root.tpNatural = text.trim() !== "false" }
    }
    function controlScrollDelta(dy, inverted) {
        const notch = Math.abs(dy) >= 120 && Math.abs(dy) % 120 === 0
        return (notch ? dy : (root.tpNatural ? -dy : dy)) / 120 * 0.05
    }

    // ---- Per-app volume mixer (opened with the small arrow in the volume popup) ----
    // Every app that has an audio stream is listed (playing or paused), one row per app. Apps that are running and can
    // make sound but have no stream right now (Telegram, Discord, ...) are listed too, and THEIR slider works as well:
    // the volume you set is remembered and applied the moment the app starts making sound.
    readonly property var appNames: ({
        steam: "Steam", telegram: "Telegram", discord: "Discord", vesktop: "Discord", spotify: "Spotify",
        torbrowser: "Tor Browser", firefox: "Firefox", chrome: "Chrome", chromium: "Chromium", brave: "Brave",
        vlc: "VLC", mpv: "mpv", zoom: "Zoom", slack: "Slack", teams: "Teams", signal: "Signal",
        element: "Element", obs: "OBS", whatsapp: "WhatsApp", thunderbird: "Thunderbird", skype: "Skype"
    })
    function friendly(str) {      // "steamwebhelper" -> "Steam", "org.telegram.desktop" -> "Telegram"
        const n = String(str || "").toLowerCase().replace(/[^a-z0-9]/g, "")
        for (const k in appNames) if (n.indexOf(k) >= 0) return appNames[k]
        return ""
    }
    function appName(n) {
        const p = n.properties
        return friendly(p["application.process.binary"]) || friendly(p["application.name"])
               || p["application.name"] || n.description || n.name
    }
    readonly property var rawStreams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio !== null)
    PwObjectTracker { objects: root.rawStreams }
    function buildGroups(list) {
        const map = {}, out = []
        for (let i = 0; i < list.length; i++) {
            const n = list[i]
            if (!n.ready) continue
            const nm = appName(n)
            if (!map[nm]) { map[nm] = { name: nm, nodes: [] }; out.push(map[nm]) }
            map[nm].nodes.push(n)
        }
        out.sort((a, b) => a.name.localeCompare(b.name))
        return out
    }
    readonly property var appGroups: buildGroups(rawStreams)

    property var runningClasses: []
    Process {
        id: clientsProc
        command: ["sh", "-c", "hyprctl clients -j | jq -r '.[].class'"]
        stdout: StdioCollector {
            onStreamFinished: {                          // the same apps as before: keep the list, so the rows are not built again
                const now = text.trim().split("\n").filter((c, i, a) => a.indexOf(c) === i).sort()
                if (now.join("\n") !== root.runningClasses.join("\n")) root.runningClasses = now
            }
        }
    }
    function refreshClients() { clientsProc.running = true }
    function computeSilent() {
        const have = {}
        appGroups.forEach(g => { have[g.name] = true })
        const out = []
        runningClasses.forEach(c => { const f = friendly(c); if (f && !have[f] && out.indexOf(f) < 0) out.push(f) })
        return out
    }
    readonly property var silentApps: computeSilent()
    readonly property var appRows: {
        const rows = appGroups.slice()
        silentApps.forEach(nm => rows.push({ name: nm, nodes: [] }))
        return rows
    }

    // Remembered per-app volumes: { "Telegram": { vol: 0.4, muted: false }, ... }
    property var appPrefs: ({})
    Process {
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", root.stateDir + "/app-volumes.json"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: { try { root.appPrefs = JSON.parse(text) } catch (e) {} }
        }
    }
    Process { id: prefsSave }
    Timer {
        id: prefsSaveTimer
        interval: 500
        onTriggered: {
            prefsSave.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/app-volumes.json\"", "_", root.stateDir, JSON.stringify(root.appPrefs)]
            prefsSave.running = true
        }
    }
    function setPref(name, vol, muted) {
        const p = Object.assign({}, appPrefs)
        const old = p[name] || { vol: 1.0, muted: false }
        p[name] = { vol: vol !== undefined ? vol : old.vol, muted: muted !== undefined ? muted : old.muted }
        appPrefs = p
        prefsSaveTimer.restart()
    }
    // When a stream appears for an app with a remembered volume, apply it (once per stream)
    property var appliedNodes: ({})
    function applyPrefs() {
        for (const g of appGroups) {
            const pref = appPrefs[g.name]
            if (!pref) continue
            for (const n of g.nodes) {
                if (!n.audio || appliedNodes[n.id]) continue
                n.audio.volume = pref.vol
                n.audio.muted = pref.muted
                appliedNodes[n.id] = true
            }
        }
    }
    Timer { id: applyTimer; interval: 500; onTriggered: root.applyPrefs() }   // a moment after the stream appears
    onAppGroupsChanged: applyTimer.restart()

    Component {
        id: appMixer
        Column {
            width: parent ? parent.width : 300
            spacing: 12

            Rectangle { width: parent.width; height: 1; color: root.theme.muted }

            Text {
                visible: root.appRows.length === 0
                text: "No apps with audio"
                color: root.theme.dim
                font.family: root.theme.font; font.pixelSize: root.theme.size - 1
            }

            Repeater {
                model: root.appRows
                delegate: ColumnLayout {
                    id: appRow
                    required property var modelData
                    readonly property bool hasStream: modelData.nodes.length > 0
                    readonly property var pref: root.appPrefs[modelData.name]
                    width: parent.width
                    spacing: 4

                    readonly property real avgVol: {
                        if (!hasStream) return pref ? pref.vol : 1.0
                        let sum = 0, cnt = 0
                        for (const n of modelData.nodes) if (n.audio) { sum += n.audio.volume; cnt++ }
                        return cnt > 0 ? sum / cnt : (pref ? pref.vol : 1.0)
                    }
                    readonly property bool allMuted: {
                        if (!hasStream) return pref ? pref.muted : false
                        let any = false
                        for (const n of modelData.nodes) if (n.audio) { any = true; if (!n.audio.muted) return false }
                        return any
                    }
                    // Volume is written two ways: through Quickshell and through wpctl (the stream's PipeWire id),
                    // so the slider works whichever of them the app's stream accepts.
                    property real pendingVol: -1
                    function sendWp() {
                        // third path: the PulseAudio sink-input API, which pipewire-pulse applies to every app
                        Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/appvol.sh", modelData.name, String(Math.round(pendingVol * 100))])
                        for (const n of modelData.nodes) Quickshell.execDetached(["wpctl", "set-volume", String(n.id), pendingVol.toFixed(3)])
                        pendingVol = -1
                    }
                    Timer { id: wpTimer; interval: 70; onTriggered: if (appRow.pendingVol >= 0) appRow.sendWp() }
                    function setVol(v) {
                        for (const n of modelData.nodes) if (n.audio) n.audio.volume = v
                        pendingVol = v
                        if (!wpTimer.running) { sendWp(); wpTimer.start() }
                        root.setPref(modelData.name, v, undefined)
                    }
                    function toggleMute() {
                        const m = !allMuted
                        for (const n of modelData.nodes) {
                            if (n.audio) n.audio.muted = m
                            Quickshell.execDetached(["wpctl", "set-mute", String(n.id), m ? "1" : "0"])
                        }
                        Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/appvol.sh", modelData.name, m ? "mute" : "unmute"])
                        root.setPref(modelData.name, undefined, m)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: appRow.modelData.name
                            color: root.theme.fg
                            font.family: root.theme.font; font.pixelSize: root.theme.size - 1
                        }
                        Text {
                            visible: !appRow.hasStream
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: "  not playing now"
                            color: root.theme.dim
                            font.family: root.theme.font; font.pixelSize: root.theme.size - 3
                        }
                        Item { visible: appRow.hasStream; Layout.fillWidth: true }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            text: appRow.allMuted ? "\uf026" : "\uf028"
                            color: appRow.allMuted ? root.theme.red : root.theme.icon
                            font.family: root.theme.font; font.pixelSize: root.theme.size + 1
                            MouseArea { anchors { fill: parent; margins: -4 } onClicked: appRow.toggleMute() }
                        }
                        Slider {
                            Layout.fillWidth: true
                            theme: root.theme
                            value: appRow.avgVol
                            onMoved: v => appRow.setVol(Math.max(0, Math.min(1, v)))
                        }
                        Text {
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(appRow.avgVol * 100) + "%"
                            color: root.theme.fg
                            font.family: root.theme.font; font.pixelSize: root.theme.size - 2
                        }
                    }
                }
            }
        }
    }

    // ---- Night mode (blue light filter, hyprsunset). Shown under the brightness slider. ----
    property bool nightOn: false
    Process {
        command: ["sh", "-c", "sh \"$HOME/.config/hypr/scripts/nightmode.sh\" status"]
        running: true
        stdout: StdioCollector { onStreamFinished: root.nightOn = text.trim() === "on" }
    }
    function toggleNight() {
        nightOn = !nightOn
        Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/nightmode.sh", nightOn ? "on" : "off"])
        osd.showMessage("night", nightOn ? "Night mode on" : "Night mode off", "")
    }
    Component {
        id: nightMixer
        Column {
            width: parent ? parent.width : 280
            spacing: 12
            Rectangle { width: parent.width; height: 1; color: root.theme.muted }
            RowLayout {
                width: parent.width
                Text {
                    Layout.fillWidth: true
                    text: "\uf186   Night mode"
                    color: root.theme.fg
                    font.family: root.theme.font; font.pixelSize: root.theme.size
                }
                Toggle { theme: root.theme; on: root.nightOn; onToggled: root.toggleNight() }
            }
        }
    }

    // ---- Power mode (power-profiles-daemon) and keep awake: in the battery popup, and in Settings > System ----
    property bool powerModes: false                       // is the service there? (it starts by itself when it is asked)
    Process {
        running: true
        command: ["busctl", "--system", "get-property", "org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles", "org.freedesktop.UPower.PowerProfiles", "ActiveProfile"]
        onExited: code => root.powerModes = code === 0
    }
    property bool keepAwake: false                        // the screen stays on until this is switched off or you log out
    function setAwake(on) { keepAwake = on; osd.showMessage("awake", on ? "Keep awake on" : "Keep awake off", "") }
    IpcHandler {
        target: "awake"
        function toggle(): void { root.setAwake(!root.keepAwake) }
        function status(): string { return root.keepAwake ? "on" : "off" }
    }
    Component {
        id: battControls
        ColumnLayout {
            spacing: 12
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.theme.muted }
            PowerModes { visible: root.powerModes; theme: root.theme }
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: "\uf0f4   Keep awake"; color: root.theme.fg; font.family: root.theme.font; font.pixelSize: root.theme.size }
                Toggle { theme: root.theme; on: root.keepAwake; onToggled: root.keepAwake = !root.keepAwake }
            }
        }
    }

    // ---- Game mode (SUPER + SHIFT + G): scripts/game.sh for Hyprland and the wallpaper, here the notifications, the glass and the power mode ----
    property bool gameMode: false
    property var powerBefore: null
    function setGame(on) {
        gameMode = on
        Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/game.sh", on ? "on" : "off"])
        if (powerModes) {
            if (on && PowerProfiles.hasPerformanceProfile && !UPower.onBattery) { powerBefore = PowerProfiles.profile; PowerProfiles.profile = PowerProfile.Performance }
            else if (!on && powerBefore !== null) { PowerProfiles.profile = powerBefore; powerBefore = null }
        }
        osd.showMessage("game", on ? "Game mode on" : "Game mode off", "")
    }
    Process {
        running: true                                     // the bar was restarted in the middle of a game
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/game.sh", "status"]
        stdout: StdioCollector { onStreamFinished: root.gameMode = text.trim() === "on" }
    }
    IpcHandler {
        target: "game"
        function toggle(): void { root.setGame(!root.gameMode) }
        function status(): string { return root.gameMode ? "on" : "off" }
    }

    // ---- Who is listening or watching: apps that record from a microphone (PipeWire links) or have the camera open (scripts/camwatch.sh) ----
    readonly property var micLinks: Pipewire.linkGroups.values.filter(g => g.source !== null && g.target !== null && g.target.isStream
                                                                           && !g.source.isSink && !g.source.isStream && g.target.audio !== null)
    PwObjectTracker { objects: root.micLinks.concat(root.micLinks.map(g => g.target)) }
    readonly property var micApps: {
        const out = []
        for (const g of micLinks) {
            if (g.state !== PwLinkState.Active) continue      // the app is connected, but does not listen now
            const n = appName(g.target)
            if (out.indexOf(n) < 0) out.push(n)
        }
        return out
    }
    property var camApps: []
    Process {
        id: camProc
        running: true
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/camwatch.sh"]
        stdout: SplitParser { onRead: line => root.camApps = line.split(",").filter(s => s !== "").map(s => root.friendly(s) || (s === "pipewire" ? "an app" : s)) }
        onExited: camRetry.restart()
    }
    Timer { id: camRetry; interval: 30000; onTriggered: camProc.running = true }

    // ---- Updates: looked up a minute after the login and then every six hours ----
    property bool showUpdates: true
    property int updateCount: 0
    Process {
        running: true
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/updates.sh", "status"]
        stdout: StdioCollector { onStreamFinished: root.showUpdates = text.trim() !== "off" }
    }
    Process {
        id: updProc
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/updates.sh", "count"]
        stdout: StdioCollector { onStreamFinished: { const n = parseInt(text); if (!isNaN(n)) root.updateCount = n } }
    }
    Timer { interval: 60000; running: root.showUpdates; onTriggered: updProc.running = true }
    Timer { interval: 6 * 3600 * 1000; repeat: true; running: root.showUpdates; onTriggered: updProc.running = true }
    function setShowUpdates(on) {
        showUpdates = on
        Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/updates.sh", on ? "on" : "off"])
    }
    function installUpdates() {
        const s = Quickshell.env("HOME") + "/.config/hypr/scripts/"
        Quickshell.execDetached(["sh", s + "run-in-terminal.sh", "sh", s + "updates.sh", "install"])
    }
    function undoUpdate() {
        const s = Quickshell.env("HOME") + "/.config/hypr/scripts/"
        Quickshell.execDetached(["sh", s + "run-in-terminal.sh", "sh", s + "updates.sh", "undo"])
    }
    IpcHandler {
        target: "updates"
        function refresh(): void { updProc.running = true }
    }

    // ---- Brightness: updates instantly in the bar, applies to the hardware at most every 60 ms ----
    function setBrightness(v) {
        brightPct = Math.max(0.01, Math.min(1, v))
        pendingBright = brightPct
        brightDirty = true
        if (!brightThrottle.running) flushBrightness()
    }
    function flushBrightness() {
        brightDirty = false
        Quickshell.execDetached(["brightnessctl", "-q", "set", Math.round(pendingBright * 100) + "%"])
        brightThrottle.start()
    }
    Timer { id: brightThrottle; interval: 60; onTriggered: if (root.brightDirty) root.flushBrightness() }

    // Backup path: scripts/brightness.sh also calls  qs -p <shell.qml> ipc call bar brightness
    IpcHandler {
        target: "bar"
        function brightness(): void { brightProc.running = true }
    }

    function closePanel() {
        if (openPanel !== "") { closedName = openPanel; closedAt = Date.now() }
        settling = true; settleTimer.restart()             // (first, so there is no moment in which a hover popup could open)
        openPanel = ""
    }
    function togglePanel(name) {
        if (openPanel === name) { closePanel(); return }
        if (closedName === name && Date.now() - closedAt < 400) return   // the outside click was on this very icon
        panelScreen = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        openPanel = name
        activePopup = "panel"                              // any hover popup that is still open disappears at once
    }
    // a panel (Wi-Fi, Bluetooth, clock) opens only on the screen you are on, not on every screen at once
    property string panelScreen: ""
    // while a panel is open, and until it has faded out, the hover popups of the bar stay away
    property bool settling: false
    Timer { id: settleTimer; interval: 200; onTriggered: root.settling = false }
    readonly property bool panelBusy: openPanel !== "" || settling
    function onPanelScreen(scr) { return panelScreen === "" || !scr || scr.name === panelScreen }

    // ---- Keyboard layout indicator (EN / RU), updated by Hyprland events ----
    property string kbLayout: "EN"
    property string kbName: ""
    readonly property var kbCodes: ({ English: "EN", Russian: "RU", German: "DE", French: "FR", Spanish: "ES", Uzbek: "UZ",
        Turkish: "TR", Arabic: "AR", Italian: "IT", Ukrainian: "UA", Chinese: "ZH", Japanese: "JA", Korean: "KO",
        Portuguese: "PT", Polish: "PL", Kazakh: "KK", Kyrgyz: "KY", Tajik: "TG", Persian: "FA", Hindi: "HI" })
    function layoutCode(name) {
        const w = name.split(/[ (]/)[0]
        return kbCodes[w] !== undefined ? kbCodes[w] : name.substring(0, 2).toUpperCase()
    }
    function setLayout(name, announce) {
        const code = layoutCode(name)
        const changed = code !== kbLayout
        kbName = name
        kbLayout = code
        // info box when the layout is switched (not while the bar starts)
        if (announce && osdReady && changed) osd.showMessage("keyboard", name, "Keyboard layout: " + code)
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") setLayout(event.data.split(",").slice(1).join(","), true)
        }
    }
    Process {
        command: ["sh", "-c", "hyprctl devices -j | jq -r '.keyboards[] | select(.main == true) | .active_keymap' | head -n1"]
        running: true
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.setLayout(text.trim(), false) }
    }

    // ---- Clock app: timer, alarm, stopwatch, notes (the engine keeps running when the panel is closed) ----
    ClockEngine { id: clockEngine; panelOpen: root.openPanel === "clock" }
    AlarmRing { theme: root.theme; engine: clockEngine }

    // ---- Desktop widgets ----
    // The clock's place is remembered in ~/.local/state/krmv-setup/clock-position
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/krmv-setup"

    // ---- Network speed: one small /sys read every 2 s, shared by the bar chip and the desktop card ----
    property string netIface: ""
    property real netRxBytes: 0
    property real netTxBytes: 0
    property real netDownRate: 0              // bytes / second
    property real netUpRate: 0
    property real netPrevRx: 0
    property real netPrevTx: 0
    property real netPrevAt: 0

    function fmtRate(v) {
        v = Math.max(0, v)
        if (v >= 1048576) return (v / 1048576).toFixed(1) + "M"
        if (v >= 1024) return (v / 1024).toFixed(v >= 10240 ? 0 : 1) + "K"
        return Math.round(v) + "B"
    }
    function fmtBytes(v) {
        v = Math.max(0, v)
        if (v >= 1073741824) return (v / 1073741824).toFixed(2) + " GB"
        if (v >= 1048576) return (v / 1048576).toFixed(1) + " MB"
        if (v >= 1024) return (v / 1024).toFixed(1) + " KB"
        return Math.round(v) + " B"
    }
    readonly property string netSpeedText: "\u2193 " + fmtRate(netDownRate) + " \u2191 " + fmtRate(netUpRate)
    readonly property string netSpeedTip: "Interface: " + (netIface !== "" ? netIface : "none")
                                          + "\nReceived: " + fmtBytes(netRxBytes)
                                          + "\nSent: " + fmtBytes(netTxBytes)
                                          + "\nSpeed: \u2193 " + fmtRate(netDownRate) + " \u2191 " + fmtRate(netUpRate)

    Process {
        id: netSpeedProc
        command: ["sh", "-c", "iface=$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}'); [ -n \"$iface\" ] || iface=$(ls /sys/class/net 2>/dev/null | grep -E '^(en|eth|wl)' | head -1); [ -n \"$iface\" ] || exit 0; echo \"$iface\"; cat /sys/class/net/$iface/statistics/rx_bytes 2>/dev/null || echo 0; cat /sys/class/net/$iface/statistics/tx_bytes 2>/dev/null || echo 0"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split("\n")
                if (p.length < 3 || p[0] === "") return
                if (p[0] !== root.netIface) root.netPrevAt = 0   // interface changed: skip the first rate sample
                root.netIface = p[0]
                const rx = parseFloat(p[1]) || 0, tx = parseFloat(p[2]) || 0
                const now = Date.now()
                if (root.netPrevAt > 0) {
                    const dt = Math.max(0.1, (now - root.netPrevAt) / 1000)
                    root.netDownRate = Math.max(0, (rx - root.netPrevRx) / dt)
                    root.netUpRate = Math.max(0, (tx - root.netPrevTx) / dt)
                }
                root.netPrevRx = rx; root.netPrevTx = tx; root.netPrevAt = now
                root.netRxBytes = rx; root.netTxBytes = tx
            }
        }
    }
    Timer {
        interval: 2000; running: root.widgetEnabled.netspeed === true || root.widgetEnabled.netspeedbar === true; repeat: true; triggeredOnStart: true
        onTriggered: netSpeedProc.running = true
    }

    property bool moveMode: false
    property int clockX: -1
    property int clockY: -1
    Process {
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", root.stateDir + "/clock-position"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/)
                if (p.length === 2 && !isNaN(p[0]) && !isNaN(p[1])) { root.clockX = parseInt(p[0]); root.clockY = parseInt(p[1]) }
            }
        }
    }
    // Places of the two cards (the clock keeps its own file, clock-position). -1 = default place under the clock.
    property int netX: -1
    property int netY: -1
    property int mediaX: -1
    property int mediaY: -1
    Process {
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", root.stateDir + "/card-positions"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(/\s+/).map(v => parseInt(v))
                if (p.length === 4 && p.every(v => !isNaN(v))) { root.netX = p[0]; root.netY = p[1]; root.mediaX = p[2]; root.mediaY = p[3] }
            }
        }
    }
    Process { id: posSave }
    function savePositions(pos) {
        // only widgets that were switched on in the editor are moved; the others keep their place
        if (pos.clockOn) { clockX = Math.round(pos.clock[0]); clockY = Math.round(pos.clock[1]) }
        if (pos.netOn) { netX = Math.round(pos.net[0]); netY = Math.round(pos.net[1]) }
        if (pos.mediaOn) { mediaX = Math.round(pos.media[0]); mediaY = Math.round(pos.media[1]) }
        posSave.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s %s' \"$2\" \"$3\" > \"$1/clock-position\" && printf '%s %s %s %s' \"$4\" \"$5\" \"$6\" \"$7\" > \"$1/card-positions\"",
                           "_", stateDir, String(clockX), String(clockY), String(netX), String(netY), String(mediaX), String(mediaY)]
        posSave.running = true
    }
    function resetPositions() {
        clockX = -1; clockY = -1; netX = -1; netY = -1; mediaX = -1; mediaY = -1
        posSave.command = ["sh", "-c", "rm -f \"$1/clock-position\" \"$1/card-positions\"", "_", stateDir]
        posSave.running = true
    }
    // Default places (docs/concept.png): the player top left, the clock right of the middle, the network speed bottom right.
    // They are parts of the screen, so they fit every resolution.
    readonly property var deskScreen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    readonly property int deskW: deskScreen ? deskScreen.width : 1920
    readonly property int deskH: deskScreen ? deskScreen.height : 1080
    readonly property int netPosX: netX >= 0 ? netX : Math.max(0, Math.min(deskW - netWindow.width - 10, Math.round(deskW * 0.858 - netWindow.width / 2)))
    readonly property int netPosY: netY >= 0 ? netY : Math.max(0, Math.min(deskH - netWindow.height - 10, Math.round(deskH * 0.873 - netWindow.height / 2)))
    readonly property int mediaPosX: mediaX >= 0 ? mediaX : Math.round(deskW * 0.018)
    readonly property int mediaPosY: mediaY >= 0 ? mediaY : Math.max(44, Math.round(deskH * 0.0815))
    // Which desktop widgets are switched on. All of them are on until you switch one off.
    property var widgetEnabled: ({ clock: true, netspeed: true, netspeedbar: true, mediaout: true })
    readonly property var widgetList: [
        { id: "clock", name: "Clock", enabled: widgetEnabled.clock !== false },
        { id: "netspeedbar", name: "Network speed (top bar)", enabled: widgetEnabled.netspeedbar === true },
        { id: "netspeed", name: "Network speed (desktop)", enabled: widgetEnabled.netspeed === true },
        { id: "mediaout", name: "Media player", enabled: widgetEnabled.mediaout === true }
    ]
    function setWidgetEnabled(id, on) {
        const w = Object.assign({}, widgetEnabled)
        w[id] = on
        widgetEnabled = w
        // feedback: a small info box says what happened
        let nm = id
        for (const it of widgetList) if (it.id === id) nm = it.name
        if (osdReady) osd.showMessage("widget", nm + (on ? " is ON" : " is OFF"), "")
        widgetsSave.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/widgets.json\"", "_", stateDir, JSON.stringify(w)]
        widgetsSave.running = true
    }
    function toggleWidget(id) { setWidgetEnabled(id, widgetEnabled[id] !== true) }
    // SUPER + SHIFT + W calls:  qs -p <shell.qml> ipc call widgets move
    // Toggles: qs -p <shell.qml> ipc call widgets netspeed | netspeedbar | mediaout
    IpcHandler {
        target: "widgets"
        function move(): void { root.moveMode = true }
        function clock(): void { if (clockEngine.ringing) clockEngine.dismiss(); else root.togglePanel("clock") }   // SUPER + C (stops an alarm that rings)
        function netspeed(): void { root.toggleWidget("netspeed") }          // desktop card
        function netspeedbar(): void { root.toggleWidget("netspeedbar") }    // top bar
        function mediaout(): void { root.toggleWidget("mediaout") }
        function status(): string { return JSON.stringify(root.widgetEnabled) }   // qs -p <shell.qml> ipc call widgets status
    }
    Process {
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", root.stateDir + "/widgets.json"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.widgetEnabled = Object.assign({ clock: true, netspeed: true, netspeedbar: true, mediaout: true }, JSON.parse(text)) }
                catch (e) {}
            }
        }
    }
    Process { id: widgetsSave }

    // Options of the desktop widgets (Settings > Widgets): the clock's day / date, 12 or 24 hour time, decoration and size
    property var widgetOpts: ({ clockDay: true, clockDate: true, clock24h: true, clockDecor: true, clockSize: 1 })
    Process {
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", root.stateDir + "/widget-options.json"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: { try { root.widgetOpts = Object.assign({}, root.widgetOpts, JSON.parse(text)) } catch (e) {} }
        }
    }
    Process { id: optsSave }
    function setWidgetOption(key, value) {
        const o = Object.assign({}, widgetOpts)
        o[key] = value
        widgetOpts = o
        optsSave.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/widget-options.json\"", "_", stateDir, JSON.stringify(o)]
        optsSave.running = true
    }

    // Password dialog (polkit agent) in the bar's theme. Loaded on its own so that an old Quickshell without the
    // polkit module cannot break the bar: then the stock hyprpolkitagent is started instead.
    Process {
        id: polkitFallback
        command: ["sh", "-c", "for b in /usr/lib/hyprpolkitagent/hyprpolkitagent /usr/libexec/hyprpolkitagent; do [ -x \"$b\" ] && exec \"$b\"; done; systemctl --user start hyprpolkitagent.service"]
    }
    // polkit-stock file (Settings > Password dialog) = use the classic hyprpolkitagent dialog instead of the themed one
    Process {
        id: polkitMode
        command: ["sh", "-c", "test -e \"$1/polkit-stock\"", "_", root.stateDir]
        running: true
        onExited: (code, st) => {
            if (code === 0) { polkitFallback.running = true; return }
            const c = Qt.createComponent("PolkitDialog.qml")
            const finish = () => {
                if (c.status === Component.Ready) { root.polkitObj = c.createObject(root, { theme: root.theme }); polkitBackup.start() }
                else if (c.status === Component.Error) { console.warn("PolkitDialog: " + c.errorString()); polkitFallback.running = true }
            }
            if (c.status === Component.Loading) c.statusChanged.connect(finish)
            else finish()
        }
    }
    // Live switching (Settings > Password dialog): the classic agent must be gone before the themed one can register.
    property var polkitObj: null
    Process { id: polkitStopStock; command: ["sh", "-c", "systemctl --user stop hyprpolkitagent.service 2>/dev/null; pkill -x hyprpolkitagent 2>/dev/null; true"]
        onExited: polkitStart.start() }
    Timer { id: polkitStart; interval: 700
        onTriggered: {
            if (root.polkitObj) return
            const c = Qt.createComponent("PolkitDialog.qml")
            if (c.status === Component.Ready) root.polkitObj = c.createObject(root, { theme: root.theme })
            else { console.warn("PolkitDialog: " + c.errorString()); polkitFallback.running = true }
        }
    }
    IpcHandler {
        target: "polkit"
        function themed(): void { polkitBackup.stop(); polkitStopStock.running = true }
        function classic(): void {
            if (root.polkitObj) { root.polkitObj.destroy(); root.polkitObj = null }
            polkitBackup.stop()
            polkitFallback.running = true
        }
    }
    // Safety net: if the themed agent could not register, the classic one takes over (a second agent just exits).
    Timer { id: polkitBackup; interval: 6000; onTriggered: polkitFallback.running = true }
    DesktopClock {
        id: clockWidget
        visible: !root.moveMode && root.widgetEnabled.clock !== false
        posX: root.clockX
        posY: root.clockY
        showDay: root.widgetOpts.clockDay !== false
        showDate: root.widgetOpts.clockDate !== false
        use24Hour: root.widgetOpts.clock24h === true
        withDecor: root.widgetOpts.clockDecor !== false
        sizeScale: root.widgetOpts.clockSize ? root.widgetOpts.clockSize : 1
        onMoveRequested: root.moveMode = true
    }
    DesktopWidgetWindow {
        id: netWindow
        visible: !root.moveMode && root.widgetEnabled.netspeed === true
        posX: root.netPosX
        posY: root.netPosY
        onMoveRequested: root.moveMode = true
        NetSpeedWidget {
            theme: root.theme
            iface: root.netIface
            downText: root.fmtRate(root.netDownRate) + "/s"
            upText: root.fmtRate(root.netUpRate) + "/s"
            receivedText: root.fmtBytes(root.netRxBytes)
            sentText: root.fmtBytes(root.netTxBytes)
        }
    }
    DesktopWidgetWindow {
        id: mediaWindow
        visible: !root.moveMode && root.widgetEnabled.mediaout === true && mediaCard.player !== null       // no player open: nothing to show
        posX: root.mediaPosX
        posY: root.mediaPosY
        onMoveRequested: root.moveMode = true
        MediaOutputWidget { id: mediaCard; theme: root.theme }
    }
    Switcher { theme: root.theme }
    Overview { theme: root.theme }                          // SUPER + Tab: all workspaces at once
    PhoneShare { theme: root.theme }                        // SUPER + SHIFT + F: files to and from a phone over Wi-Fi
    Welcome { theme: root.theme; app: settingsApp; ethernet: root.ethUp }        // only at the first login
    Fans { id: fans; theme: root.theme; looking: root.activePopup === "fans" }   // HP OMEN / Victus: needs the Omen Control app
    Component { id: cpuProcs; Procs { theme: root.theme; kind: "cpu" } }         // the heaviest programs, in the CPU and RAM popups
    Component { id: memProcs; Procs { theme: root.theme; kind: "mem" } }

    // The Settings app (SUPER + I): sidebar with pages, backend is scripts/settings-api.sh
    property bool settingsOpen: false
    onSettingsOpenChanged: if (settingsOpen) settingsApp.onScreen = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    SettingsApp {
        id: settingsApp
        open: root.settingsOpen
        onAnimPicked: (key, value) => {
            root.anims = Object.assign({}, root.anims, { [key]: value })
            if (key === "popup" || key === "speed") previewTimer.restart()
        }
        theme: root.theme
        hasBattery: root.hasBatt
        powerModes: root.powerModes
        keepAwake: root.keepAwake
        onKeepAwakePicked: on => root.keepAwake = on
        gameMode: root.gameMode
        onGameModePicked: on => root.setGame(on)
        showUpdates: root.showUpdates
        updateCount: root.updateCount
        onShowUpdatesPicked: on => root.setShowUpdates(on)
        onUpdateRequested: { root.settingsOpen = false; root.installUpdates() }
        onUndoUpdateRequested: { root.settingsOpen = false; root.undoUpdate() }
        widgets: root.widgetList
        widgetOpts: root.widgetOpts
        onOptionChanged: (key, value) => root.setWidgetOption(key, value)
        onCloseRequested: root.settingsOpen = false
        onWidgetToggled: (id, on) => root.setWidgetEnabled(id, on)
        onMoveWidgetsRequested: { root.settingsOpen = false; root.moveMode = true }
        onAppearanceChanged: cfg => root.applyConfig(cfg)
        onTouchpadNaturalChanged: on => root.tpNatural = on
        onIdentifyScreens: { root.identifying = true; identifyTimer.restart() }
    }
    // Settings > Display > Identify: the name of every screen, big, in its middle for a few seconds
    property bool identifying: false
    Timer { id: identifyTimer; interval: 3000; onTriggered: root.identifying = false }
    Variants {
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                required property var modelData
                screen: modelData
                visible: root.identifying
                implicitWidth: 520; implicitHeight: 150
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "krmv-identify"
                color: "transparent"
                Rectangle {
                    anchors.fill: parent
                    color: root.theme.surface
                    border.width: 2; border.color: root.theme.icon
                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: /^(eDP|LVDS|DSI)/.test(modelData.name) ? "Laptop" : (modelData.model || modelData.name); color: root.theme.bright; font.bold: true
                               font.family: root.theme.font; font.pixelSize: 48 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.name + "   " + modelData.width + " \u00d7 " + modelData.height
                               color: root.theme.dim; font.family: root.theme.font; font.pixelSize: 16 }
                    }
                }
            }
        }
    }
    IpcHandler {
        target: "settings"
        function open(): void { root.settingsOpen = true }
        function openPage(page: int): void { settingsApp.page = page; root.settingsOpen = true }
        function close(): void { root.settingsOpen = false }
        function toggle(): void { root.settingsOpen = !root.settingsOpen }
    }
    WidgetMover {
        visible: root.moveMode
        theme: root.theme
        widgets: root.widgetList
        clockOpts: root.widgetOpts
        startX: clockWidget.curX
        startY: clockWidget.curY
        faceW: clockWidget.width
        faceH: clockWidget.height
        netStartX: root.netPosX
        netStartY: root.netPosY
        mediaStartX: root.mediaPosX
        mediaStartY: root.mediaPosY
        onDone: positions => { root.savePositions(positions); root.moveMode = false }
        onResetRequested: { root.resetPositions(); root.moveMode = false }
        onCancelled: root.moveMode = false
        onWidgetToggled: (id, on) => root.setWidgetEnabled(id, on)
    }

    // ---- On-screen display for volume / brightness (Fn keys, scroll, sliders) and for messages ----
    Osd { id: osd; theme: root.theme }
    // scripts show a message with:  qs -p <shell.qml> ipc call osd message <icon> <text> <second line>
    IpcHandler {
        target: "osd"
        function message(icon: string, text: string, sub: string): void { osd.showMessage(icon, text, sub) }
        function mediakey(action: string): void { root.mediaKeyAction = action; mediaKeyTimer.restart() }
    }

    // ---- Screen recorder (SUPER + SHIFT + R) ----
    Recorder { id: recorder; theme: root.theme }

    // ---- Media keys ----
    function pickMediaPlayer() {
        const ps = Mpris.players.values
        let paused = null
        for (let i = 0; i < ps.length; i++) {
            if (ps[i].isPlaying) return ps[i]
            if (paused === null && ps[i].playbackState === MprisPlaybackState.Paused) paused = ps[i]
        }
        return paused !== null ? paused : (ps.length > 0 ? ps[0] : null)
    }
    readonly property var mediaPlayer: pickMediaPlayer()
    // The info box appears ONLY for the media keys (the key script calls: ipc call osd mediakey <action>),
    // not when you click inside the player or press space in a video.
    property string mediaKeyAction: ""
    Timer { id: mediaKeyTimer; interval: 220; onTriggered: root.mediaKeyOsd() }     // let the player update first
    function mediaKeyOsd() {
        const p = mediaPlayer
        if (p === null) { osd.showMessage("music", "No media player", ""); return }
        if (mediaKeyAction === "next") osd.showMessage("next", p.trackTitle, p.trackArtist)
        else if (mediaKeyAction === "previous") osd.showMessage("prev", p.trackTitle, p.trackArtist)
        else osd.showMessage(p.isPlaying ? "play" : "pause", p.isPlaying ? "Playing" : "Paused", p.trackTitle)
    }
    Timer { interval: 4000; running: true; onTriggered: root.osdReady = true }
    // the app list of the mixer is read when the popup opens, so it is ready before the small arrow is clicked
    onVolEngagedChanged: if (volEngaged) refreshClients()
    onVolumeChanged: if (osdReady && !volEngaged) osd.show("volume", volume, muted)
    onMutedChanged: if (osdReady && !volEngaged) osd.show("volume", volume, muted)
    onBrightPctChanged: if (osdReady && hasBright && !brightEngaged) osd.show("brightness", brightPct, false)

    // ---- Notification daemon + popups (replaces mako) ----
    Notifications {
        id: notifications
        theme: root.theme
        quiet: root.gameMode
        // the Wi-Fi / Bluetooth panel opens in the same corner: the notifications step aside
        sideShift: (root.openPanel === "wifi" || root.openPanel === "bt") && root.onPanelScreen(Quickshell.screens[0]) ? 352 : 0
    }

    // ---- Data collection (event driven or slow polling, to save battery) ----
    Process {
        id: statsProc
        command: ["sh", "-c", "head -1 /proc/stat; grep -E '^(MemTotal|MemAvailable)' /proc/meminfo; cut -d' ' -f1-3 /proc/loadavg; df -h --output=used,size,pcent / | tail -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                const c = l[0].trim().split(/\s+/).slice(1).map(Number)
                const idle = c[3] + c[4]
                const total = c.reduce((a, b) => a + b, 0)
                let pct = "measuring..."
                if (root.lastTotal > 0) pct = Math.round(100 * (1 - (idle - root.lastIdle) / (total - root.lastTotal))) + "%"
                root.lastTotal = total
                root.lastIdle = idle
                root.cpuTip = "CPU\nUsage: " + pct + "\nLoad: " + l[3].trim()

                const mt = parseInt(l[1].replace(/\D/g, "")) / 1048576
                const ma = parseInt(l[2].replace(/\D/g, "")) / 1048576
                root.memTip = "RAM\nUsed: " + (mt - ma).toFixed(1) + " GB\nFree: " + ma.toFixed(1) + " GB\nTotal: " + mt.toFixed(1) + " GB"

                const d = l[4].trim().split(/\s+/)
                root.diskTip = "Disk (/)\nUsed: " + d[0] + "\nTotal: " + d[1] + "\nUsage: " + d[2]
            }
        }
    }
    // CPU/RAM/disk are only sampled while one of those icons is hovered
    onStatsActiveChanged: if (statsActive) lastTotal = 0
    Timer {
        interval: 500; running: root.statsActive; repeat: true; triggeredOnStart: true
        onTriggered: statsProc.running = true
    }

    Process {
        id: brightProc
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(",")
                root.hasBright = p.length >= 4
                if (root.hasBright && !root.brightDirty) root.brightPct = (parseFloat(p[3]) || 0) / 100
            }
        }
    }
    // The kernel announces every backlight change (Fn keys, brightnessctl, other apps) via udev:
    // zero polling, and the bar updates instantly. stdbuf keeps the output line-buffered.
    Process {
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--subsystem-match=backlight"]
        running: true
        stdout: SplitParser { onRead: brightDebounce.restart() }
    }
    Timer { id: brightDebounce; interval: 40; onTriggered: brightProc.running = true }
    Process {
        id: wifiProc
        command: ["sh", "-c", "nmcli radio wifi; echo --; nmcli -t -f TYPE,STATE device; echo --; nmcli -t -f active,signal,ssid dev wifi list --rescan no | grep '^yes:' | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("--\n")
                root.wifiOn = (parts[0] || "").trim() === "enabled"
                const devs = (parts[1] || "").trim().split("\n")
                root.ethUp = devs.indexOf("ethernet:connected") >= 0
                const wifiUp = devs.indexOf("wifi:connected") >= 0
                const w = (parts[2] || "").trim().match(/^yes:(\d+):(.*)$/)          // yes:<signal>:<name>  (a colon in the name is written \:)
                root.wifiSignal = w ? parseInt(w[1]) : 0
                root.wifiName = w ? w[2].replace(/\\:/g, ":") : ""
                root.netType = root.ethUp ? "ethernet" : (wifiUp ? "wifi" : "none")
            }
        }
    }
    // NetworkManager tells us about changes: no polling needed for the internet icon
    Process {
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser { onRead: nmDebounce.restart() }
    }
    Timer { id: nmDebounce; interval: 400; onTriggered: wifiProc.running = true }
    Process {
        id: btProc
        command: ["sh", "-c", "bluetoothctl show | grep -q 'Powered: yes' && echo on || echo off"]
        stdout: StdioCollector { onStreamFinished: root.btOn = text.trim() === "on" }
    }
    Process {
        id: batProc
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/battery.sh", "read"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                root.hasBat = l.length >= 2 && l[0] !== ""
                if (root.hasBat) {
                    root.batPct = parseInt(l[0])
                    root.batCharging = l[1] === "Charging" || l[1] === "Full"
                }
            }
        }
    }
    Timer {   // safety net for things without events: every 20 s
        interval: 20000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: { wifiProc.running = true; btProc.running = true; brightProc.running = true }
    }
    Timer {   // is there a battery at all? (laptop yes, desktop PC no) - checked at start and every 5 minutes
        interval: 300000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: batProc.running = true
    }
    Timer {   // only used when UPower is not available
        interval: 60000; running: !root.upOk; repeat: true; triggeredOnStart: true
        onTriggered: batProc.running = true
    }

    // ---- Per screen: bar + panels ----
    Variants {
        model: Quickshell.screens

        Scope {
            id: scope
            required property var modelData

            PanelWindow {
                id: bar
                readonly property real popupMax: Math.max(300, Math.min(900, scope.modelData.height - 60))
                screen: scope.modelData
                anchors { top: true; left: true; right: true }
                implicitHeight: 32
                color: root.theme.surface
                IdleInhibitor { window: bar; enabled: root.keepAwake }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Qt.rgba(1, 1, 1, 0.05) }      // a hair of an edge

                // Left
                RowLayout {
                    id: leftRow
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                    spacing: 14

                    Chip { theme: root.theme; icon: "\uf303"; onClicked: Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/launcher.sh"]) }

                    Workspaces { theme: root.theme; model: Hyprland.workspaces }
                }

                // Center
                Clock {
                    id: barClock
                    anchors.centerIn: parent
                    theme: root.theme
                    engine: clockEngine
                    suppressPopup: root.panelBusy
                    lit: root.openPanel === "clock"
                    activePopup: root.activePopup
                    onPopupRequested: root.activePopup = "clock"
                    onClicked: root.togglePanel("clock")
                    onDayClicked: date => { clockEngine.askDay = date; if (root.openPanel !== "clock") root.togglePanel("clock") }
                }

                // Now playing: centered in the free space between the left group and the clock,
                // with equal breathing room on both sides instead of being glued to the clock.
                MediaWidget {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.round((leftRow.x + leftRow.width + barClock.x - width) / 2)
                    theme: root.theme
                    maxWidth: Math.max(120, barClock.x - (leftRow.x + leftRow.width) - 48)
                    activePopup: root.activePopup; suppress: root.panelBusy
                    onPopupRequested: root.activePopup = "media"
                }

                // Right. On a small (or strongly scaled) screen it must not run into the clock: first the network speed makes room, then
                // the CPU / RAM / disk icons. They come back when there is room again.
                RowLayout {
                    id: rightRow
                    property bool roomNet: true
                    property bool roomSys: true
                    onImplicitWidthChanged: Qt.callLater(fit)
                    Connections { target: bar; function onWidthChanged() { Qt.callLater(rightRow.fit) } }
                    function fit() {
                        const w = c => c.implicitWidth + spacing
                        const net = root.widgetEnabled.netspeedbar === true ? w(netChip) : 0
                        const sys = w(cpuChip) + w(memChip) + w(diskChip) + (fans.installed ? w(fanChip) : 0)
                        const rest = implicitWidth - (netChip.visible ? w(netChip) : 0) - (cpuChip.visible ? sys : 0)
                        const room = bar.width / 2 - barClock.width / 2 - 36
                        roomNet = rest + sys + net <= room
                        roomSys = rest + sys <= room
                    }
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 12 }
                    spacing: 14

                    Chip {                                            // recording: a red dot and the time; a click stops it
                        theme: root.theme
                        visible: recorder.active
                        icon: "\uf111"; iconColor: root.theme.red
                        label: recorder.time
                        reserveLabel: recorder.seconds < 3600 ? "00:00" : "0:00:00"
                        tip: "Recording\nClick to stop"
                        popupId: "rec"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "rec"
                        onClicked: recorder.stop()
                    }
                    Chip {
                        theme: root.theme
                        visible: root.camApps.length > 0
                        icon: "\uf030"; iconColor: root.theme.yellow
                        tip: "Camera in use: " + root.camApps.join(", ")
                        popupId: "cam"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "cam"
                        onClicked: { settingsApp.page = 6; root.settingsOpen = true }
                    }
                    Chip {
                        theme: root.theme
                        visible: root.micApps.length > 0
                        icon: "\uf130"; iconColor: root.theme.yellow
                        tip: "Microphone in use: " + root.micApps.join(", ")
                        popupId: "mic"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "mic"
                        onClicked: { settingsApp.page = 3; root.settingsOpen = true }
                    }
                    Chip {
                        theme: root.theme
                        visible: root.gameMode
                        icon: "\uf11b"
                        tip: "Game mode is on\nClick to switch it off"
                        popupId: "game"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "game"
                        onClicked: root.setGame(false)
                    }
                    Chip {
                        theme: root.theme
                        visible: root.showUpdates && root.updateCount > 0
                        icon: "\uf019"
                        label: String(root.updateCount)
                        tip: root.updateCount + (root.updateCount === 1 ? " update" : " updates") + "\nClick to install"
                        popupId: "upd"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "upd"
                        onClicked: root.installUpdates()
                    }
                    Chip {
                        theme: root.theme
                        visible: root.keepAwake
                        icon: "\uf0f4"
                        tip: "Keep awake is on\nClick to switch it off"
                        popupId: "awake"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "awake"
                        onClicked: root.setAwake(false)
                    }

                    Chip {
                        id: netChip
                        theme: root.theme
                        popupId: "netspeed"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "netspeed"
                        visible: root.widgetEnabled.netspeedbar === true && rightRow.roomNet
                        icon: "\uDB81\uDCC5"
                        label: root.netSpeedText
                        reserveLabel: "\u2193 99.9M \u2191 99.9M"
                        tip: root.netSpeedTip
                    }

                    Chip { id: cpuChip; visible: rightRow.roomSys; theme: root.theme; icon: "\uf2db"; tip: root.cpuTip; footer: cpuProcs; popupId: "cpu"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "cpu"; onEngagedChanged: root.cpuHover = engaged }
                    Chip { id: memChip; visible: rightRow.roomSys; theme: root.theme; ramIcon: true;  tip: root.memTip; footer: memProcs; popupId: "mem"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "mem"; onEngagedChanged: root.memHover = engaged }
                    Chip { id: diskChip; visible: rightRow.roomSys; theme: root.theme; icon: "\uf0a0"; tip: root.diskTip; popupId: "disk"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "disk"; onHoveredChanged: root.diskHover = hovered }
                    Chip {
                        id: fanChip
                        theme: root.theme
                        visible: fans.installed && rightRow.roomSys
                        icon: "\udb80\ude10"
                        iconColor: fans.ok ? (fans.st.boost ? root.theme.red : root.theme.icon) : root.theme.muted
                        tip: fans.tip
                        footer: fans.controls
                        popupId: "fans"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "fans"
                        onClicked: fans.openApp()
                    }

                    Chip {
                        theme: root.theme
                        icon: "\uf11c"
                        label: root.kbLayout
                        tip: "Current layout: " + root.kbLayout + (root.kbName !== "" ? " (" + root.kbName + ")" : "")
                             + "\nClick: next layout"
                             + "\nRight-click: layouts"
                        popupId: "kb"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "kb"
                        onClicked: Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
                        onRightClicked: { settingsApp.page = 4; root.settingsOpen = true }
                    }

                    Chip {
                        theme: root.theme
                        popupId: "bright"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "bright"
                        visible: root.hasBright
                        icon: "\uf185"
                        label: Math.round(root.brightPct * 100) + "%"
                        reserveLabel: "100%"
                        slider: true
                        sliderValue: root.brightPct
                        sliderTitle: "Brightness " + Math.round(root.brightPct * 100) + "%"
                        extra: nightMixer
                        maxHeight: 190
                        onSliderMoved: v => root.setBrightness(v)
                        onEngagedChanged: root.brightEngaged = engaged
                        onScrolled: (dy, inv) => root.setBrightness(root.brightPct + root.controlScrollDelta(dy, inv))
                    }

                    Chip {
                        theme: root.theme
                        popupId: "vol"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "vol"
                        icon: root.muted ? "\uf026" : "\uf028"
                        iconColor: root.muted ? root.theme.red : root.theme.icon
                        label: Math.round(root.volume * 100) + "%"
                        reserveLabel: "100%"
                        slider: true
                        sliderValue: root.volume
                        sliderTitle: (root.muted ? "Volume (muted) " : "Volume ") + Math.round(root.volume * 100) + "%"
                        extra: appMixer
                        maxHeight: root.appRows.length <= 6 ? 500 : bar.popupMax
                        onSliderMoved: v => root.setVolume(v)
                        onClicked: root.toggleMute()
                        onEngagedChanged: root.volEngaged = engaged
                        onScrolled: (dy, inv) => root.setVolume(root.volume + root.controlScrollDelta(dy, inv))
                    }

                    Chip {
                        theme: root.theme
                        popupId: "net"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "net"
                        // ethernet / wifi / off - follows the internet status
                        icon: root.netType === "ethernet" ? "\uDB80\uDE00" : "\uDB81\uDDAA"
                        // the Wi-Fi symbol shows the signal strength; with Wi-Fi off it is shown dimmed with a slash (and in a readable colour)
                        wifiLevel: root.netType === "ethernet" ? -1 : ((root.wifiOn || root.netType === "wifi") ? root.wifiLevel : 0)
                        wifiOff: root.netType !== "ethernet" && !root.wifiOn && root.netType !== "wifi"
                        iconColor: root.netType !== "none" ? root.theme.icon : root.theme.fg
                        lit: root.openPanel === "wifi"
                        tip: (root.netType === "ethernet" ? "Ethernet connected" + (root.wifiName ? "\nWi-Fi: " + root.wifiName : "")
                            : root.netType === "wifi" ? root.wifiName
                            : (root.wifiOn ? "Not connected" : "Internet off"))
                        onClicked: root.togglePanel("wifi")
                    }

                    Chip {
                        theme: root.theme
                        popupId: "bt"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "bt"
                        icon: "\uf293"
                        iconColor: root.btOn ? root.theme.icon : root.theme.muted
                        lit: root.openPanel === "bt"
                        tip: root.btOn ? "Bluetooth on" : "Bluetooth off"
                        onClicked: root.togglePanel("bt")
                    }

                    Chip {
                        theme: root.theme
                        popupId: "batt"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "batt"
                        visible: root.hasBatt
                        batteryLevel: Math.round(root.battPct); batteryCharging: root.battCharging       // a drawn battery with the charge in it
                        iconColor: root.theme.icon
                        label: Math.round(root.battPct) + "%"
                        tip: root.batTip
                        footer: battControls
                    }

                    // Tray
                    Repeater {
                        model: SystemTray.items
                        delegate: MouseArea {
                            id: trayItem
                            required property var modelData
                            visible: !root.theme.trayHide.some(h => (String(modelData.id) + " " + String(modelData.title)).toLowerCase().indexOf(h) >= 0)
                            implicitWidth: 20; implicitHeight: 20
                            Component.onCompleted: console.log("tray item:", modelData.id, "|", modelData.title)      // README: how to hide a tray icon
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton) modelData.secondaryActivate()
                                else if (mouse.button === Qt.RightButton || modelData.onlyMenu) {
                                    if (trayMenu.isOpen) trayMenu.closeMenu(); else trayMenu.openMenu()
                                } else focusProc.running = true   // jump to the app's window if it has one
                            }
                            // Left click: focus the app's window (switches to its workspace). No window? Let the app open it.
                            Process {
                                id: focusProc
                                command: ["sh", "-c", "sh \"$HOME/.config/hypr/scripts/focus-app.sh\" \"$1\" \"$2\"", "_", String(trayItem.modelData.id), String(trayItem.modelData.title)]
                                onExited: code => { if (code !== 0) trayItem.modelData.activate() }
                            }
                            TrayMenu { id: trayMenu; theme: root.theme; sni: trayItem.modelData; target: trayItem
                                       popupId: "tray:" + trayItem.modelData.id; activePopup: root.activePopup; onPopupRequested: root.activePopup = popupId; maxHeight: bar.popupMax }
                            IconImage { anchors.fill: parent; source: trayItem.modelData.icon }
                        }
                    }

                    // Power button at the far right edge: opens the power menu
                    Chip {
                        theme: root.theme
                        popupId: "power"; activePopup: root.activePopup; suppress: root.panelBusy; onPopupRequested: root.activePopup = "power"
                        icon: "\uf011"
                        tip: "Power menu"
                        onClicked: { root.activePopup = "panel"; root.powerOpen = true }
                    }
                }
            }

            NetPanel {
                screen: scope.modelData
                theme: root.theme
                wifiOn: root.wifiOn
                ethernet: root.ethUp
                cut: root.openPanel !== "" && root.openPanel !== "wifi"
                open: root.openPanel === "wifi" && root.onPanelScreen(scope.modelData)
                onCloseRequested: root.closePanel()
                onPowerChanged: on => root.wifiOn = on
            }

            ClockPanel {
                screen: scope.modelData
                theme: root.theme
                engine: clockEngine
                cut: root.openPanel !== "" && root.openPanel !== "clock"
                open: root.openPanel === "clock" && root.onPanelScreen(scope.modelData)
                onCloseRequested: root.closePanel()
            }

            PowerMenu {
                screen: scope.modelData
                theme: root.theme
                open: root.powerOpen
                onCloseRequested: root.powerOpen = false
            }

            BtPanel {
                screen: scope.modelData
                theme: root.theme
                btOn: root.btOn
                cut: root.openPanel !== "" && root.openPanel !== "bt"
                open: root.openPanel === "bt" && root.onPanelScreen(scope.modelData)
                onCloseRequested: root.closePanel()
                onPowerChanged: on => root.btOn = on
            }
        }
    }
}
