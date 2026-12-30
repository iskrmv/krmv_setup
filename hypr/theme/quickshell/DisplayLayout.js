.pragma library
// DisplayLayout.js - the maths behind Settings > Display (no drawing here, so it can be tested on its own).
// A screen ("mon") is the JSON that `display.sh json` prints for it:
//   { name, desc, internal, enabled, w, h, rate, x, y, scale, transform, mirror, vrr, bitdepth, cm, mmW, mmH, modes: ["1920x1080@144.00", ...] }
// Positions are in LOGICAL pixels (the pixel size divided by the scale, swapped when the screen is turned), like Hyprland uses them.

// ---------------------------------------------------------------- sizes
function logicalW(m) { return Math.round((m.transform % 2 === 1 ? m.h : m.w) / m.scale) }
function logicalH(m) { return Math.round((m.transform % 2 === 1 ? m.w : m.h) / m.scale) }
function placed(list) { return list.filter(m => m.enabled && !m.mirror) }         // the screens that take part in the layout
function byName(list, name) { for (let i = 0; i < list.length; i++) if (list[i].name === name) return list[i]; return null }
function copy(list) { return list.map(m => Object.assign({}, m)) }

// what people call it: "Laptop", else the model on the box, else the connector (added when two screens would have the same name)
function nice(list, m) {
    const base = o => o.internal ? "Laptop" : (o.model ? o.model.replace(/^DELL /, "Dell ") : o.name)
    const n = base(m)
    return list.some(o => o.name !== m.name && base(o) === n) ? n + " (" + m.name + ")" : n
}
// connector names in a message -> the names people know
function niceText(list, text) {
    let t = text
    for (const m of list) t = t.split(m.name).join(nice(list, m))
    return t
}

// ---------------------------------------------------------------- scale
// Hyprland only accepts a scale that gives whole logical pixels (1920 / 1.25 = 1536 is fine, 1920 / 1.75 = 1097.1 is not) and works
// in steps of 1/120. A scale is "valid" for a resolution when both sides divide cleanly.
function validScale(w, h, s) {
    const k = Math.round(s * 120)
    return k > 0 && (w * 120) % k === 0 && (h * 120) % k === 0
}
// the valid scale closest to s
function nearestValid(w, h, s) {
    const k0 = Math.round(s * 120)
    for (let d = 0; d <= 240; d++) {
        if (k0 - d >= 60 && validScale(w, h, (k0 - d) / 120)) return (k0 - d) / 120
        if (validScale(w, h, (k0 + d) / 120)) return (k0 + d) / 120
    }
    return 1
}
// what a screen of this size and resolution should probably use (about 110 pixels per inch at 100%)
function recommendedScale(m, w, h) {
    if (!m.mmW || m.mmW < 50) return 1
    const ppi = w / (m.mmW / 25.4)
    return Math.max(1, nearestValid(w, h, Math.round(ppi / 110 * 4) / 4))
}
// the few scales offered as buttons: 100 / 125 / 150 / 175 / 200 / 250 / 300 % where they are valid for this resolution (an invalid one is
// replaced by the nearest valid scale, e.g. 175% -> 166.7% on 1920x1080), plus the current and the recommended scale
function scaleChoices(m, w, h) {
    const nice = [1, 1.25, 1.5, 1.75, 2, 2.5, 3]
    const out = []
    const has = s => out.some(o => Math.abs(o - s) < 0.001)
    for (const n of nice) {
        const s = validScale(w, h, n) ? n : nearestValid(w, h, n)
        if (Math.abs(s - n) <= 0.1 && !has(s) && (w / s >= 960 || s === 1)) out.push(s)
    }
    const rec = recommendedScale(m, w, h)
    const keep = [1, rec]
    if (m.w === w && m.h === h && validScale(w, h, m.scale)) keep.push(m.scale)
    for (const k of keep) if (!has(k)) out.push(k)
    out.sort((a, b) => a - b)
    while (out.length > 6) {                        // too many: drop the biggest one that is not current / recommended / 100%
        for (let i = out.length - 1; i >= 0; i--) if (!keep.some(k => Math.abs(k - out[i]) < 0.001)) { out.splice(i, 1); break }
    }
    return out
}
function pct(s) { return Math.round(s * 100) + "%" }

// ---------------------------------------------------------------- modes
function resolutions(m) {                          // ["2560x1440", "1920x1080", ...] largest first (Hyprland lists them like that)
    const out = []
    for (const md of m.modes || []) { const r = md.split("@")[0]; if (out.indexOf(r) < 0) out.push(r) }
    if (out.length === 0) out.push(m.w + "x" + m.h)
    return out
}
function native(m) { return resolutions(m)[0] }
// is this resolution (at this rate) one that the screen lists itself?
function listed(m, res) { return (m.modes || []).some(md => md.split("@")[0] === res) }
// sizes worth a button in the custom panel: the common ones that are not in the screen's own list, no bigger than the screen
function suggestions(m) {
    const n = native(m).split("x").map(Number)
    return ["2560x1440", "1920x1200", "1920x1080", "1680x1050", "1600x900", "1440x1080", "1280x1024", "1280x960", "1280x800", "1280x720", "1024x768"].filter(r => {
        const p = r.split("x").map(Number)
        return p[0] <= n[0] && p[1] <= n[1] && !listed(m, r)
    }).slice(0, 6)
}
// what is wrong with a typed size, in plain words ("" = fine)
function checkCustom(m, w, h, hz) {
    if (!(w >= 640 && h >= 480)) return "The smallest size is 640 \u00d7 480."
    if (w > 7680 || h > 4320) return "The biggest size is 7680 \u00d7 4320."
    if (w % 2 || h % 2) return "Width and height must be even numbers."
    if (!(hz >= 24 && hz <= 500)) return "The refresh rate must be between 24 and 500 Hz."
    return ""
}
function rates(m, res) {                           // [165, 144, 120, 60, 59.94] for one resolution, highest first
    const out = []
    for (const md of m.modes || []) {
        const p = md.split("@")
        if (p[0] !== res) continue
        const r = Math.round(parseFloat(p[1]) * 100) / 100
        if (out.indexOf(r) < 0) out.push(r)
    }
    out.sort((a, b) => b - a)
    return out.length ? out : [Math.round(m.rate * 100) / 100]
}
function rateLabel(r) { return (Math.abs(r - Math.round(r)) < 0.005 ? String(Math.round(r)) : r.toFixed(2)) + " Hz" }
function inches(m) { return m.mmW > 0 && m.mmH > 0 ? Math.round(Math.sqrt(m.mmW * m.mmW + m.mmH * m.mmH) / 25.4 * 10) / 10 : 0 }

// ---------------------------------------------------------------- layout
function overlaps(a, b) {
    return a.x < b.x + logicalW(b) && b.x < a.x + logicalW(a) && a.y < b.y + logicalH(b) && b.y < a.y + logicalH(a)
}
function touches(a, b) {                           // share a piece of an edge (the mouse can cross from one to the other)
    const ax2 = a.x + logicalW(a), ay2 = a.y + logicalH(a), bx2 = b.x + logicalW(b), by2 = b.y + logicalH(b)
    const vert = (ax2 === b.x || bx2 === a.x) && a.y < by2 && b.y < ay2
    const horz = (ay2 === b.y || by2 === a.y) && a.x < bx2 && b.x < ax2
    return vert || horz
}
// problems of a layout, in plain words ("" = fine)
function problem(list) {
    const p = placed(list)
    if (p.length === 0) return "At least one screen must stay on."
    for (let i = 0; i < p.length; i++)
        for (let j = i + 1; j < p.length; j++)
            if (overlaps(p[i], p[j])) return p[i].name + " and " + p[j].name + " overlap."
    if (p.length > 1)
        for (const a of p) if (!p.some(b => b !== a && touches(a, b))) return a.name + " does not touch another screen: the mouse cannot reach it."
    return ""
}
// top left of the layout at 0,0 (Hyprland does not need it, but saved positions stay tidy)
function normalize(list) {
    const p = placed(list)
    if (p.length === 0) return list
    const mx = Math.min.apply(null, p.map(m => m.x)), my = Math.min.apply(null, p.map(m => m.y))
    for (const m of p) { m.x -= mx; m.y -= my }
    return list
}
// put screen `name` next to the others, as close as possible to where it was dropped (px, py), edges snapped together
function snap(list, name, px, py) {
    const a = byName(list, name)
    if (!a) return list
    const others = placed(list).filter(m => m.name !== name)
    if (others.length === 0) { a.x = 0; a.y = 0; return list }
    const aw = logicalW(a), ah = logicalH(a)
    let best = null
    const tryAt = (x, y) => {
        const t = { x: x, y: y, w: a.w, h: a.h, scale: a.scale, transform: a.transform }
        if (others.some(o => overlaps(t, o))) return
        const d = Math.hypot(x - px, y - py)
        if (best === null || d < best.d) best = { x: x, y: y, d: d }
    }
    // slide along an edge: free position, kept so that at least `minTouch` pixels touch, then lined up with nearby edges
    const along = (free, len, olo, olen) => {
        const minTouch = Math.min(len, olen, 120)
        let v = Math.max(olo - len + minTouch, Math.min(olo + olen - minTouch, free))
        const tol = Math.max(48, Math.round(Math.min(len, olen) * 0.08))
        const cands = [olo, olo + olen - len, Math.round(olo + (olen - len) / 2)]
        for (const c of cands) if (Math.abs(v - c) <= tol) { v = c; break }
        return v
    }
    for (const b of others) {
        const bw = logicalW(b), bh = logicalH(b)
        tryAt(b.x + bw, along(py, ah, b.y, bh))           // right of b
        tryAt(b.x - aw, along(py, ah, b.y, bh))           // left of b
        tryAt(along(px, aw, b.x, bw), b.y + bh)           // below b
        tryAt(along(px, aw, b.x, bw), b.y - ah)           // above b
        // the exact corners/edges too, so a screen can always be lined up with a neighbour
        tryAt(b.x + bw, b.y); tryAt(b.x - aw, b.y); tryAt(b.x, b.y + bh); tryAt(b.x, b.y - ah)
    }
    if (best === null) {                                     // nothing fits (should not happen): right of everything
        const right = Math.max.apply(null, others.map(o => o.x + logicalW(o)))
        best = { x: right, y: 0 }
    }
    a.x = best.x; a.y = best.y
    return list
}
// a screen changed its size (resolution, scale or rotation): move the screens right of it / below it along, then fix what is left
function resized(list, name, oldW, oldH) {
    const s = byName(list, name)
    if (!s || !s.enabled || s.mirror) return normalize(list)
    const dw = logicalW(s) - oldW, dh = logicalH(s) - oldH
    for (const m of placed(list)) {
        if (m === s) continue
        if (m.x >= s.x + oldW) m.x += dw
        if (m.y >= s.y + oldH) m.y += dh
    }
    return repair(list, name)
}
// every screen that overlaps or floats on its own is snapped back to the others (the screen `keep` is left where it is)
function repair(list, keep) {
    const p = placed(list)
    const order = p.filter(m => m.name === keep).concat(p.filter(m => m.name !== keep).sort((a, b) => a.x - b.x || a.y - b.y))
    for (let i = 1; i < order.length; i++) {
        const m = order[i]
        const before = order.slice(0, i)
        const bad = before.some(o => overlaps(m, o)) || !before.some(o => touches(m, o))
        if (bad) {
            // snap against the screens fixed so far only
            const sub = before.concat([m])
            snap(sub, m.name, m.x, m.y)
        }
    }
    return normalize(list)
}
// a screen is switched on (or stops mirroring): it goes to the right of the others
function placeNew(list, name) {
    const m = byName(list, name)
    const others = placed(list).filter(o => o.name !== name)
    if (!m) return list
    if (others.length === 0) { m.x = 0; m.y = 0; return list }
    const right = Math.max.apply(null, others.map(o => o.x + logicalW(o)))
    const top = Math.min.apply(null, others.map(o => o.y))
    return normalize(snap(list, name, right, top))
}

// ---------------------------------------------------------------- saving
// one line per screen for `display.sh apply` (the same columns as monitors.tsv):
// name  mode  position  scale  transform  mirror  enabled  vrr  bitdepth  cm
function fmtScale(s) { return String(Math.round(s * 1000000) / 1000000) }
function toTsv(list) {
    return list.map(m => [m.name, m.w + "x" + m.h + "@" + (Math.round(m.rate * 100) / 100).toFixed(2),
                          m.mirror ? "auto" : m.x + "x" + m.y, fmtScale(m.scale), String(m.transform), m.mirror || "",
                          m.enabled ? "1" : "0", m.vrr === undefined || m.vrr === null ? "" : String(m.vrr),
                          String(m.bitdepth || 8), m.cm || ""].join("\t")).join("\n")
}
// the parts that matter when comparing the draft with what is on now
function sig(list) { return toTsv(list) }
