// ClockEngine.qml - the brain of the clock app: timer, stopwatch (with laps), alarms, calendar reminders, and the ringing.
// It keeps running when the panel is closed, and everything is remembered in ~/.local/state/krmv-setup (clock.json, alarms.json,
// timer.json, stopwatch.json, reminders.json), so a restart of the bar loses nothing.
// After the laptop slept: an alarm or timer whose moment passed during sleep rings when it wakes up (alarms up to 30 min late,
// with "(missed while asleep)"). An alarm never rings twice for the same minute, also not after a restart.
import QtQuick
import Quickshell
import Quickshell.Io
import "ClockLogic.js" as L

Scope {
    id: eng
    property bool panelOpen: false                        // the panel asks for faster updates while it is visible
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/krmv-setup"
    property real nowMs: Date.now()
    property real lastCheckMs: Date.now() - 60000         // an alarm that came due while the bar restarted still rings (lastFired keeps it to once)

    // ---- settings (clock.json) ----
    property int snoozeMin: 5
    property int ringMin: 5                               // the sound stops by itself after this many minutes
    property var lastFired: ({})                          // alarm id -> "date time" it rang at

    // ---- timer ----
    property int timerTotal: 0                            // seconds of the current (or last) timer
    property real timerEndsAt: 0                          // ms since 1970 while running
    property real timerPausedLeft: 0                      // seconds left while paused
    property string timerState: "idle"                    // idle | running | paused
    property string timerLabel: ""
    readonly property real timerLeft: timerState === "running" ? Math.max(0, (timerEndsAt - nowMs) / 1000)
                                      : (timerState === "paused" ? timerPausedLeft : timerTotal)

    // ---- stopwatch ----
    property bool swRunning: false
    property real swStartedAt: 0
    property real swBase: 0                               // ms collected before the last start
    property var laps: []                                 // total ms at each lap press, oldest first
    readonly property real swElapsed: swRunning ? swBase + (nowMs - swStartedAt) : swBase

    // ---- alarms: [{ id, time: "07:30", label, days: [1..7] (empty = once), enabled }] ----
    property var alarms: []
    property var snoozes: []                              // [{ kind, id, title, sub, at }] waiting to ring again
    readonly property real snoozeAt: snoozes.reduce((best, x) => best === 0 || x.at < best ? x.at : best, 0)

    property var askDay: null                             // a day clicked in the popup of the bar's clock: the panel opens there
    // ---- calendar reminders: [{ id, date: "2026-11-20", time: "14:30", text, done }] ----
    property var reminders: []
    function noteKey(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
    }
    function remindersOn(key) { return reminders.filter(r => r.date === key).sort((x, y) => x.time < y.time ? -1 : 1) }
    readonly property var reminderCount: { const m = {}; for (const x of reminders) m[x.date] = (m[x.date] || 0) + 1; return m }
    function hasReminder(key) { return reminderCount[key] !== undefined }
    // the next few that are still to come, soonest first
    function upcoming(n) {
        return reminders.filter(x => !x.done).sort((x, y) => (x.date + x.time) < (y.date + y.time) ? -1 : 1).slice(0, n)
    }
    // id -1 = a new one, else the reminder with that id is changed
    function saveReminder(id, key, time, text) {
        const v = String(text || "").trim()
        const t = L.normTime(time)
        if (v === "" || t === "") return false
        if (id < 0) reminders = reminders.concat([{ id: Date.now() + Math.floor(Math.random() * 1000), date: key, time: t, text: v, done: false }])
        else { forget("reminder", id); reminders = reminders.map(x => x.id === id ? { id: id, date: key, time: t, text: v, done: false } : x) }
        saveReminders(); checkReminders()
        return true
    }
    function removeReminder(id) { forget("reminder", id); reminders = reminders.filter(x => x.id !== id); saveReminders() }
    function setReminderDone(id, on) {
        if (on) forget("reminder", id)
        reminders = reminders.map(x => x.id === id ? Object.assign({}, x, { done: on }) : x); saveReminders()
    }
    function checkReminders() {
        if (!ready) return
        const now = new Date(), today = noteKey(now)
        const nowStr = today + " " + L.pad(now.getHours()) + ":" + L.pad(now.getMinutes())
        const old = now.getTime() - 14 * 86400000
        const keep = reminders.filter(x => !(x.done && new Date(x.date + "T" + x.time + ":00").getTime() < old))
        if (keep.length !== reminders.length) { reminders = keep; saveReminders() }
        // it stays "not done" until you close its window, so a restart of the bar cannot lose one
        for (const x of keep.filter(x => !x.done && (x.date + " " + x.time) <= nowStr).sort((x, y) => (x.date + x.time) < (y.date + y.time) ? -1 : 1))
            if (!snoozes.some(z => z.kind === "reminder" && z.id === x.id))
                ring("reminder", x.text, x.time + (x.date === today ? "" : "  " + Qt.formatDate(new Date(x.date + "T12:00:00"), "ddd d MMM")), x.id)
    }
    // looks right after every full minute, and at least every 20 s (a timer stands still while the laptop sleeps)
    Timer {
        id: remTimer
        interval: 1000; running: eng.reminders.some(x => !x.done); repeat: true
        onTriggered: { eng.checkReminders(); interval = Math.min(20000, 60050 - Date.now() % 60000) }
    }

    // ---- ringing: what rings now, the first one is shown (AlarmRing.qml); the others wait behind it ----
    property var queue: []                                // [{ kind: timer | alarm | reminder, id, title, sub }]
    readonly property bool ringing: queue.length > 0
    property bool soundOver: false                        // it rang long enough: the window stays, the sound does not
    readonly property bool loud: !soundOver && queue.some(x => x.kind !== "reminder")

    readonly property bool hasWork: timerState === "running" || swRunning || snoozeAt > 0 || ringing || panelOpen
                                    || alarms.some(a => a.enabled)

    // One tick per second is all alarms need; faster only while you look at the panel
    Timer {
        interval: eng.panelOpen ? (eng.swRunning ? 50 : 250) : 1000
        running: eng.hasWork
        repeat: true
        triggeredOnStart: true
        onTriggered: { eng.nowMs = Date.now(); eng.check() }
    }

    function check() {
        // the timer needs nothing from the files below; alarms wait until those are read (ready)
        // a gap of more than a few seconds = the laptop slept: look back at most 30 minutes for alarms
        if (timerState === "running" && nowMs - timerEndsAt > 3600000) { timerState = "idle"; timerEndsAt = 0; saveTimer() }   // ended long ago
        if (timerState === "running" && nowMs >= timerEndsAt) {
            const total = timerTotal, late = nowMs - timerEndsAt > 90000
            timerState = "idle"; timerEndsAt = 0; saveTimer()
            ring("timer", timerLabel !== "" ? timerLabel : "Timer finished", L.fmtDuration(total) + (late ? "  (ended while asleep)" : ""), 0)
        }
        if (!ready) return
        const again = snoozes.filter(x => nowMs >= x.at)
        if (again.length > 0) {
            snoozes = snoozes.filter(x => nowMs < x.at); saveSettings()
            for (const x of again) ring(x.kind, x.title, x.sub, x.id)
        }
        const from = Math.max(lastCheckMs, nowMs - 30 * 60000)
        lastCheckMs = nowMs
        let changed = false, fired = false
        const list = alarms.slice()
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            const due = L.dueBetween(a, from - 1000, nowMs)
            if (due < 0) continue
            const key = L.alarmKey(new Date(due))
            if (lastFired[a.id] === key) continue
            const lf = Object.assign({}, lastFired); lf[a.id] = key; lastFired = lf; fired = true
            if (!a.days || a.days.length === 0) { list[i] = Object.assign({}, a, { enabled: false }); changed = true }   // "once" alarms switch off
            ring("alarm", a.label !== "" ? a.label : "Alarm", a.time + (nowMs - due > 90000 ? "  (missed while asleep)" : ""), a.id)
        }
        if (changed) { alarms = list; saveAlarms() }
        if (fired) saveSettings()
    }

    // One window and one sound. No second notification: it stayed behind after the window was closed.
    function ring(kind, title, sub, id) {
        if (queue.some(x => x.kind === kind && x.id === id)) return
        soundOver = false; ringTimer.restart()
        queue = queue.concat([{ kind: kind, id: id, title: title, sub: sub }])
        if (kind === "reminder" && !sound.running) sound.running = true
    }
    function forget(kind, id) {                            // it was changed or removed: it must not ring any more
        if (queue.some(x => x.kind === kind && x.id === id)) queue = queue.filter(x => !(x.kind === kind && x.id === id))
        if (snoozes.some(x => x.kind === kind && x.id === id)) { snoozes = snoozes.filter(x => !(x.kind === kind && x.id === id)); saveSettings() }
    }
    function dismiss() {
        if (queue.length === 0) return
        const x = queue[0]
        queue = queue.slice(1)
        if (x.kind === "reminder") setReminderDone(x.id, true)
    }
    function snooze() {
        if (queue.length === 0) return
        const x = queue[0]
        snoozes = snoozes.concat([Object.assign({}, x, { at: Date.now() + snoozeMin * 60000 })])     // first: a reminder must not ring at once again
        queue = queue.slice(1)
        saveSettings()
    }
    function cancelSnooze() {
        const list = snoozes
        snoozes = []; saveSettings()
        for (const x of list) if (x.kind === "reminder") setReminderDone(x.id, true)
    }
    Timer { id: ringTimer; interval: eng.ringMin * 60000; onTriggered: eng.soundOver = true }
    Process {
        id: sound
        command: ["sh", "-c", "f=/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga; command -v pw-play >/dev/null 2>&1 && exec pw-play \"$f\"; exec paplay \"$f\""]
    }
    Timer { interval: 3000; running: eng.loud; repeat: true; triggeredOnStart: true; onTriggered: if (!sound.running) sound.running = true }
    onLoudChanged: if (!loud) sound.running = false

    // ---- timer controls ----
    function startTimer(sec, label) {
        if (sec <= 0) return
        timerTotal = sec; timerLabel = label || ""; nowMs = Date.now(); timerEndsAt = nowMs + sec * 1000; timerState = "running"; saveTimer()
    }
    function pauseTimer() {
        if (timerState !== "running") return
        timerPausedLeft = Math.max(0, (timerEndsAt - Date.now()) / 1000); timerState = "paused"; saveTimer()
    }
    function resumeTimer() {
        if (timerState !== "paused") return
        nowMs = Date.now(); timerEndsAt = nowMs + timerPausedLeft * 1000; timerState = "running"; saveTimer()
    }
    function addToTimer(sec) {
        if (timerState === "running") { timerEndsAt += sec * 1000; timerTotal += sec }
        else if (timerState === "paused") { timerPausedLeft += sec; timerTotal += sec }
        saveTimer()
    }
    function resetTimer() { timerState = "idle"; timerEndsAt = 0; saveTimer() }

    // ---- stopwatch controls ----
    function swToggle() {
        if (swRunning) { swBase = swElapsed; swRunning = false }
        else { nowMs = Date.now(); swStartedAt = nowMs; swRunning = true }
        saveStopwatch()
    }
    function swLap() { if (swRunning) { laps = laps.concat([swElapsed]); saveStopwatch() } }
    function swReset() { swRunning = false; swBase = 0; laps = []; saveStopwatch() }

    // ---- alarm controls ----
    function addAlarm(time, label, days) { return saveAlarm(-1, time, label, days) }
    // saveAlarm(id, ...): id -1 = a new alarm, else the alarm with that id is changed (and switched on)
    function saveAlarm(id, time, label, days) {
        const t = L.normTime(time)
        if (t === "") return false
        const d = (days || []).slice().sort((a, b) => a - b)
        let list = alarms.slice()
        if (id < 0) { id = Date.now(); list.push({ id: id, time: t, label: label || "", days: d, enabled: true }) }
        else list = list.map(a => a.id === id ? Object.assign({}, a, { time: t, label: label || "", days: d, enabled: true }) : a)
        list.sort((a, b) => a.time.localeCompare(b.time))
        settle(id, t); alarms = list; saveAlarms()
        return true
    }
    // A time that has already passed today belongs to tomorrow: it must not ring right now.
    function settle(id, time) {
        const now = new Date()
        if (time > L.pad(now.getHours()) + ":" + L.pad(now.getMinutes())) return
        const p = time.split(":"), lf = Object.assign({}, lastFired)
        lf[id] = L.alarmKey(new Date(now.getFullYear(), now.getMonth(), now.getDate(), +p[0], +p[1]))
        lastFired = lf; saveSettings()
    }
    function removeAlarm(id) { forget("alarm", id); alarms = alarms.filter(a => a.id !== id); saveAlarms() }
    function setAlarmEnabled(id, on) {
        const a = alarms.find(x => x.id === id)
        if (on && a) settle(id, a.time); else forget("alarm", id)
        alarms = alarms.map(a => a.id === id ? Object.assign({}, a, { enabled: on }) : a); saveAlarms()
    }
    function setSnooze(min) { snoozeMin = min; saveSettings() }
    function setRingMin(min) { ringMin = min; saveSettings() }

    // ---- remembered between restarts ----
    // Two changes right after each other: the second one is written when the first is done, never lost.
    component Saver: Process {
        id: sv
        property string file: ""
        property string next: ""
        function put(obj) { next = JSON.stringify(obj); if (!running) go() }
        function go() {
            command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/$3.tmp\" && mv \"$1/$3.tmp\" \"$1/$3\"", "_", eng.stateDir, next, file]
            next = ""; running = true
        }
        onExited: if (next !== "") Qt.callLater(go)
    }
    Saver { id: alarmsSave; file: "alarms.json" }
    Saver { id: timerSave; file: "timer.json" }
    Saver { id: remindersSave; file: "reminders.json" }
    Saver { id: swSave; file: "stopwatch.json" }
    Saver { id: setSave; file: "clock.json" }
    function saveReminders() { remindersSave.put(reminders) }
    function saveAlarms() { alarmsSave.put(alarms) }
    function saveTimer() { timerSave.put({ state: timerState, endsAt: timerEndsAt, total: timerTotal, pausedLeft: timerPausedLeft, label: timerLabel }) }
    function saveStopwatch() { swSave.put({ running: swRunning, startedAt: swStartedAt, base: swBase, laps: laps }) }
    function saveSettings() {
        const lf = {}                                      // only alarms that still exist
        for (const a of alarms) if (lastFired[a.id]) lf[a.id] = lastFired[a.id]
        setSave.put({ snoozeMin: snoozeMin, ringMin: ringMin, lastFired: lf, snoozes: snoozes })
    }

    component Loader2: Process {
        id: ld
        property string file: ""
        signal got(var obj)
        signal over()                                      // read, or there was nothing to read
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", eng.stateDir + "/" + file]
        running: true
        stdout: StdioCollector { onStreamFinished: { if (text.trim() !== "") { try { ld.got(JSON.parse(text)) } catch (e) {} } ld.over() } }
    }
    // One after the other: the alarms may only be looked at when it is known which ones rang already.
    property bool ready: false
    onReadyChanged: { nowMs = Date.now(); check(); checkReminders() }
    Loader2 { file: "clock.json"
              onGot: o => { eng.snoozeMin = o.snoozeMin || 5; eng.ringMin = o.ringMin || 5; eng.lastFired = o.lastFired || ({})
                            eng.snoozes = Array.isArray(o.snoozes) ? o.snoozes : [] }
              onOver: alarmsLoad.running = true }
    Loader2 { id: alarmsLoad; running: false; file: "alarms.json"; onGot: o => { if (Array.isArray(o)) eng.alarms = o }; onOver: remindersLoad.running = true }
    Loader2 { id: remindersLoad; running: false; file: "reminders.json"; onGot: o => { if (Array.isArray(o)) eng.reminders = o }; onOver: eng.ready = true }
    Loader2 { file: "stopwatch.json"
              onGot: o => { eng.swBase = o.base || 0; eng.laps = o.laps || []; eng.swStartedAt = o.startedAt || 0; eng.swRunning = o.running === true } }
    Loader2 {
        file: "timer.json"
        onGot: t => {
            eng.timerTotal = t.total || 0; eng.timerLabel = t.label || ""
            if (t.state === "paused") { eng.timerPausedLeft = t.pausedLeft; eng.timerState = "paused" }
            else if (t.state === "running") { eng.timerEndsAt = t.endsAt; eng.timerState = "running" }   // already over: check() rings it
        }
    }
}
