// ClockLogic.js - the pure functions of the clock app (timer, alarm, stopwatch). No UI in here, so they are easy to test.
.pragma library

// "25" -> 25 minutes, "1:30" -> 1 min 30 s, "0:45:00" -> 45 min, "90s" / "5m" / "1h30m" also work. Returns seconds, or -1 if invalid.
function parseDuration(text) {
    const t = String(text || "").trim().toLowerCase()
    if (t === "") return -1
    let m = t.match(/^(?:(\d+)h)?\s*(?:(\d+)m)?\s*(?:(\d+)s)?$/)
    if (m && (m[1] || m[2] || m[3])) return (+m[1] || 0) * 3600 + (+m[2] || 0) * 60 + (+m[3] || 0)
    if (/^\d+$/.test(t)) return parseInt(t, 10) * 60                       // a plain number = minutes
    m = t.match(/^(\d+):(\d{1,2})$/)
    if (m) return parseInt(m[1], 10) * 60 + parseInt(m[2], 10)             // mm:ss
    m = t.match(/^(\d+):(\d{1,2}):(\d{1,2})$/)
    if (m) return parseInt(m[1], 10) * 3600 + parseInt(m[2], 10) * 60 + parseInt(m[3], 10)   // h:mm:ss
    return -1
}

function pad(n) { return (n < 10 ? "0" : "") + n }

// 65 -> "01:05", 3725 -> "1:02:05"
function fmtDuration(sec) {
    sec = Math.max(0, Math.ceil(sec))
    const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60
    return (h > 0 ? h + ":" + pad(m) : pad(m)) + ":" + pad(s)
}

// stopwatch: milliseconds -> "01:05.3"
function fmtStopwatch(ms) {
    ms = Math.max(0, Math.floor(ms))
    const total = Math.floor(ms / 1000), tenth = Math.floor((ms % 1000) / 100)
    const h = Math.floor(total / 3600), m = Math.floor((total % 3600) / 60), s = total % 60
    return (h > 0 ? h + ":" + pad(m) : pad(m)) + ":" + pad(s) + "." + tenth
}

// Alarm times typed in any common way -> "HH:MM" ("" = invalid):
//   "7" -> 07:00, "730" / "0730" / "7:30" / "7.30" -> 07:30, "7pm" / "7:30 pm" -> 19:00 / 19:30, "12am" -> 00:00
function normTime(text) {
    let t = String(text || "").trim().toLowerCase().replace(/\s+/g, "")
    let ap = ""
    const am = t.match(/^(.*?)(am|pm|a|p)$/)
    if (am) { t = am[1]; ap = am[2][0] }
    let h, mi
    let m = t.match(/^(\d{1,2})[:.](\d{1,2})$/)
    if (m) { h = +m[1]; mi = +m[2] }
    else if ((m = t.match(/^(\d{1,2})$/))) { h = +m[1]; mi = 0 }
    else if ((m = t.match(/^(\d{1,2})(\d{2})$/))) { h = +m[1]; mi = +m[2] }
    else return ""
    if (ap !== "") {
        if (h < 1 || h > 12) return ""
        h = (h % 12) + (ap === "p" ? 12 : 0)
    }
    if (h > 23 || mi > 59) return ""
    return pad(h) + ":" + pad(mi)
}

// days: array of 1..7 (Monday = 1 ... Sunday = 7), empty = once
function dayName(d) { return ["", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][d] }
function daysText(days) {
    if (!days || days.length === 0) return "Once"
    if (days.length === 7) return "Every day"
    if (days.length === 5 && [1, 2, 3, 4, 5].every(d => days.indexOf(d) >= 0)) return "Weekdays"
    return days.slice().sort((a, b) => a - b).map(dayName).join(" ")
}

// The moment (ms) this alarm should have rung in (fromMs, toMs], or -1. Used every second, and after the laptop slept:
// an alarm whose minute passed while it was asleep still rings when it wakes up (if it is not older than the window).
function dueBetween(alarm, fromMs, toMs) {
    if (!alarm.enabled) return -1
    const parts = alarm.time.split(":")
    const end = new Date(toMs)
    for (let back = 0; back <= 1; back++) {                    // today and yesterday (a window that crosses midnight)
        const d = new Date(end.getFullYear(), end.getMonth(), end.getDate() - back, +parts[0], +parts[1], 0)
        const t = d.getTime()
        if (t <= fromMs || t > toMs) continue
        const wd = d.getDay() === 0 ? 7 : d.getDay()
        if (alarm.days && alarm.days.length > 0 && alarm.days.indexOf(wd) < 0) continue
        return t
    }
    return -1
}
function alarmKey(date) {
    return date.getFullYear() + "-" + date.getMonth() + "-" + date.getDate() + " " + pad(date.getHours()) + ":" + pad(date.getMinutes())
}
// 14:32 for a timestamp
function hhmm(ms) { const d = new Date(ms); return pad(d.getHours()) + ":" + pad(d.getMinutes()) }

// "in 7 h 30 min" for the next enabled alarm
function nextAlarmText(alarms, now) {
    let best = -1
    for (const a of alarms) {
        if (!a.enabled) continue
        for (let add = 0; add < 8; add++) {
            const d = new Date(now.getTime() + add * 86400000)
            const wd = d.getDay() === 0 ? 7 : d.getDay()
            if (a.days && a.days.length > 0 && a.days.indexOf(wd) < 0) continue
            const parts = a.time.split(":")
            const t = new Date(d.getFullYear(), d.getMonth(), d.getDate(), +parts[0], +parts[1], 0).getTime()
            if (t > now.getTime() && (best < 0 || t < best)) { best = t; break }
        }
    }
    if (best < 0) return ""
    const mins = Math.round((best - now.getTime()) / 60000)
    const h = Math.floor(mins / 60), m = mins % 60
    return "Next alarm in " + (h > 0 ? h + " h " : "") + m + " min"
}

// "14:30 dentist", "dentist at 2:30pm", "dentist 14:30" -> { time: "14:30", text: "dentist" }; time is "" when there is none in it.
// Only clear times count (with ":" or am / pm), so "buy 2 breads" stays as it is.
function splitTime(text) {
    const t = String(text || "").trim()
    const time = "(\\d{1,2}[:.]\\d{2}\\s*(?:am|pm)?|\\d{1,2}\\s*(?:am|pm))"
    let m = t.match(new RegExp("^(?:at\\s+)?" + time + "\\s+(.+)$", "i"))
    if (m && normTime(m[1]) !== "") return { time: normTime(m[1]), text: m[2].trim() }
    m = t.match(new RegExp("^(.+?)\\s+(?:at\\s+)?" + time + "$", "i"))
    if (m && normTime(m[2]) !== "") return { time: normTime(m[2]), text: m[1].trim() }
    return { time: "", text: t }
}
// "09:00" + 15 -> "09:15" (stays within the day)
function addMinutes(time, min) {
    const p = time.split(":")
    const v = Math.max(0, Math.min(1439, Math.round((+p[0] * 60 + +p[1] + min) / 5) * 5))
    return pad(Math.floor(v / 60)) + ":" + pad(v % 60)
}
// how far away a day is: "Today", "Tomorrow", "in 5 days", "3 days ago"
function dayDistance(date, now) {
    const a = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()), b = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate())
    const n = Math.round((a - b) / 86400000)
    return n === 0 ? "Today" : n === 1 ? "Tomorrow" : n === -1 ? "Yesterday" : n > 0 ? "in " + n + " days" : -n + " days ago"
}
