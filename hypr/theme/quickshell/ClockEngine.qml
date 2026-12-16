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
    property real lastCheckMs: Date.now()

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
    property real snoozeAt: 0
    property string snoozeTitle: ""

    // ---- calendar reminders: [{ id, date: "2026-11-20", time: "14:30", text, done }] ----
    property var reminders: []
    function noteKey(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
    }
    function remindersOn(key) { return reminders.filter(r => r.date === key).sort((x, y) => x.time < y.time ? -1 : 1) }
    function hasReminder(key) { return reminders.some(r => r.date === key) }
    function validTime(t) { return /^([01]\d|2[0-3]):[0-5]\d$/.test(t) }
    function addReminder(key, time, text) {
        const v = String(text || "").trim()
        const t = L.normTime(time)
        if (v === "" || t === "") return false
        reminders = reminders.concat([{ id: Date.now() + Math.floor(Math.random() * 1000), date: key, time: t, text: v, done: false }])
        saveReminders(); checkReminders()
        return true
    }
    function removeReminder(id) { reminders = reminders.filter(r => r.id !== id); saveReminders() }
    function checkReminders() {
        const now = new Date()
        const nowStr = noteKey(now) + " " + L.pad(now.getHours()) + ":" + L.pad(now.getMinutes())
        let changed = false
        const keep = []
        for (const r of reminders) {
            if (!r.done && (r.date + " " + r.time) <= nowStr) {
                Quickshell.execDetached(["notify-send", "-a", "Clock", "-u", "critical", "-i", "appointment-soon", "Reminder  " + r.time, r.text])
                r.done = true; changed = true
            }
            if (r.done && (now.getTime() - new Date(r.date + "T" + r.time + ":00").getTime()) > 14 * 86400000) { changed = true; continue }
            keep.push(r)
        }
        if (changed) { reminders = keep; saveReminders() }
    }
    Timer { interval: 20000; running: eng.reminders.length > 0; repeat: true; onTriggered: eng.checkReminders() }

    // ---- ringing ----
    property bool ringing: false
    property string ringKind: ""                          // timer | alarm
    property string ringTitle: ""
    property string ringSub: ""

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
        // a gap of more than a few seconds = the laptop slept: look back at most 30 minutes for alarms
        const from = Math.max(lastCheckMs, nowMs - 30 * 60000)
        lastCheckMs = nowMs
        if (timerState === "running" && nowMs - timerEndsAt > 3600000) { timerState = "idle"; timerEndsAt = 0; saveTimer() }   // ended long ago
        if (timerState === "running" && nowMs >= timerEndsAt) {
            const total = timerTotal, late = nowMs - timerEndsAt > 90000
            timerState = "idle"; timerEndsAt = 0; saveTimer()
            ring("timer", timerLabel !== "" ? timerLabel : "Timer finished", L.fmtDuration(total) + (late ? "  (ended while asleep)" : ""))
        }
        if (snoozeAt > 0 && nowMs >= snoozeAt) {
            snoozeAt = 0
            ring("alarm", snoozeTitle !== "" ? snoozeTitle : "Alarm", "Snoozed alarm")
        }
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
            ring("alarm", a.label !== "" ? a.label : "Alarm", a.time + (nowMs - due > 90000 ? "  (missed while asleep)" : ""))
        }
        if (changed) { alarms = list; saveAlarms() }
        if (fired) saveSettings()
    }

    // ---- ringing: a notification, a looping sound and the ring window ----
    function ring(kind, title, sub) {
        ringKind = kind; ringTitle = title; ringSub = sub; ringing = true
        Quickshell.execDetached(["notify-send", "-a", "Clock", "-u", "critical", "-i", "alarm-clock", title, sub])
    }
    function dismiss() { ringing = false }
    function snooze() { snoozeTitle = ringTitle; snoozeAt = Date.now() + snoozeMin * 60 * 1000; ringing = false }
    function cancelSnooze() { snoozeAt = 0 }
    Timer { interval: eng.ringMin * 60000; running: eng.ringing; onTriggered: eng.dismiss() }
    Process {
        id: sound
        command: ["sh", "-c", "f=/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga; command -v pw-play >/dev/null 2>&1 && exec pw-play \"$f\"; exec paplay \"$f\""]
    }
    Timer { interval: 3000; running: eng.ringing; repeat: true; triggeredOnStart: true; onTriggered: if (!sound.running) sound.running = true }
    onRingingChanged: if (!ringing) sound.running = false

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
        if (id < 0) list.push({ id: Date.now(), time: t, label: label || "", days: d, enabled: true })
        else list = list.map(a => a.id === id ? Object.assign({}, a, { time: t, label: label || "", days: d, enabled: true }) : a)
        list.sort((a, b) => a.time.localeCompare(b.time))
        alarms = list; saveAlarms()
        return true
    }
    function removeAlarm(id) { alarms = alarms.filter(a => a.id !== id); saveAlarms() }
    function setAlarmEnabled(id, on) { alarms = alarms.map(a => a.id === id ? Object.assign({}, a, { enabled: on }) : a); saveAlarms() }
    function setSnooze(min) { snoozeMin = min; saveSettings() }
    function setRingMin(min) { ringMin = min; saveSettings() }

    // ---- remembered between restarts ----
    function write(name, obj, proc) {
        proc.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$1/$3.tmp\" && mv \"$1/$3.tmp\" \"$1/$3\"", "_", stateDir, JSON.stringify(obj), name]
        proc.running = true
    }
    Process { id: alarmsSave }
    Process { id: timerSave }
    Process { id: remindersSave }
    Process { id: swSave }
    Process { id: setSave }
    function saveReminders() { write("reminders.json", reminders, remindersSave) }
    function saveAlarms() { write("alarms.json", alarms, alarmsSave) }
    function saveTimer() { write("timer.json", { state: timerState, endsAt: timerEndsAt, total: timerTotal, pausedLeft: timerPausedLeft, label: timerLabel }, timerSave) }
    function saveStopwatch() { write("stopwatch.json", { running: swRunning, startedAt: swStartedAt, base: swBase, laps: laps }, swSave) }
    function saveSettings() { write("clock.json", { snoozeMin: snoozeMin, ringMin: ringMin, lastFired: lastFired }, setSave) }

    component Loader2: Process {
        id: ld
        property string file: ""
        signal got(var obj)
        command: ["sh", "-c", "cat \"$1\" 2>/dev/null", "_", eng.stateDir + "/" + file]
        running: true
        stdout: StdioCollector { onStreamFinished: { if (text.trim() === "") return; try { ld.got(JSON.parse(text)) } catch (e) {} } }
    }
    Loader2 { file: "clock.json"
              onGot: o => { eng.snoozeMin = o.snoozeMin || 5; eng.ringMin = o.ringMin || 5; eng.lastFired = o.lastFired || ({}) } }
    Loader2 { file: "alarms.json"; onGot: o => { if (Array.isArray(o)) eng.alarms = o } }
    Loader2 { file: "reminders.json"; onGot: o => { if (Array.isArray(o)) { eng.reminders = o; eng.checkReminders() } } }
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
