// DisplayPage.qml - Settings > Display: the screens. You change a DRAFT (nothing happens yet), press Apply, and then have
// 15 seconds to keep it; if you do nothing (black screen?) the old settings come back by themselves.
//   - with two or more screens: a map; drag one to move it, the edges snap together (no gaps, no overlaps)
//   - the screen you clicked: on/off, resolution (also your own), refresh rate, scale (only values Hyprland accepts), rotation, mirror
//   - "Advanced": adaptive sync (VRR), 10-bit colour, colour mode (HDR)
//   - Apply / Keep is a bar at the bottom of the Settings window (barHost), so it is always in sight
// The maths is in DisplayLayout.js; reading and applying is display.sh (through settings-api.sh, see SettingsApp.qml).
import QtQuick
import QtQuick.Layouts
import "DisplayLayout.js" as L

ColumnLayout {
    id: page
    required property var theme
    property var monitors: []                 // from `display.sh json` (refreshed every few seconds)
    property string screenMode: "extend"
    property int screens: 1
    property bool pending: false              // applied, waiting for Keep / Go back
    property int pendingLeft: 0
    property string message: ""               // an error from Hyprland
    property bool applying: false             // display.sh is changing the screens (it checks that they really did)
    property Item barHost: null               // where the Apply / Keep bar goes
    readonly property bool barShown: dirty || pending || applying || (message !== "" && !hushed)
    property bool hushed: false               // the error was read
    onMessageChanged: hushed = false
    signal forgetRequested(string screen, string mode)
    signal modeRequested(string id)
    signal applyRequested(string lines)
    signal keepRequested()
    signal revertRequested()
    signal resetRequested()
    signal identifyRequested()
    signal pickRequested(string kind, string title, var items, string hint)

    Layout.fillWidth: true
    spacing: 16

    // ---- the draft
    property var draft: []
    property string sel: ""
    property bool dirty: false
    property bool more: false
    property bool customOpen: false
    onSelChanged: customOpen = false
    readonly property color accent: theme.icon           // as a colour (theme colours can be plain strings)
    readonly property var cur: { const m = L.byName(draft, sel); return m ? m : (draft.length ? draft[0] : null) }
    readonly property var placedList: L.placed(draft)
    readonly property string problem: L.niceText(draft, L.problem(draft))

    onMonitorsChanged: if (!dirty && !applying) load()
    onApplyingChanged: if (!applying && !dirty) load()
    property var base: []                     // what is on now (scales rounded to Hyprland's 1/120 steps, so 1.66667 == 5/3)
    function load() {
        base = L.copy(monitors).map(m => { m.scale = Math.round(m.scale * 120) / 120; return m })
        draft = L.copy(base)
        if (!L.byName(draft, sel)) {
            const f = draft.filter(m => m.focused)
            sel = f.length ? f[0].name : (draft.length ? draft[0].name : "")
        }
    }
    function edit(fn) {
        const d = L.copy(draft)
        fn(d, L.byName(d, cur ? cur.name : ""))
        draft = d
        dirty = L.sig(draft) !== L.sig(base)
        hushed = true
    }
    function discard() { dirty = false; load() }
    function apply() { if (problem !== "" || !dirty) return; applyRequested(L.toTsv(draft)); dirty = false }

    // ---- changes of the selected screen
    function setRes(res, rate) {
        edit((d, m) => {
            const ow = L.logicalW(m), oh = L.logicalH(m)
            const p = res.split("x"); m.w = parseInt(p[0]); m.h = parseInt(p[1])
            const rs = L.rates(m, res)
            m.rate = rate !== undefined ? rate : (rs.indexOf(m.rate) >= 0 ? m.rate : rs[0])
            if (!L.validScale(m.w, m.h, m.scale)) m.scale = L.nearestValid(m.w, m.h, m.scale)
            L.resized(d, m.name, ow, oh)
        })
    }
    function setRate(r) { edit((d, m) => { m.rate = r }) }
    function setScale(s) { edit((d, m) => { const ow = L.logicalW(m), oh = L.logicalH(m); m.scale = s; L.resized(d, m.name, ow, oh) }) }
    function setTransform(t) { edit((d, m) => { const ow = L.logicalW(m), oh = L.logicalH(m); m.transform = t; L.resized(d, m.name, ow, oh) }) }
    function setEnabled(on) {
        edit((d, m) => {
            m.enabled = on
            if (on) { m.mirror = ""; L.placeNew(d, m.name) }
            else {
                for (const o of d) if (o.mirror === m.name) { o.mirror = ""; L.placeNew(d, o.name) }   // nothing left to copy
                L.repair(d, "")
            }
        })
    }
    function setMirror(target) {
        edit((d, m) => {
            if (target === "") { m.mirror = ""; L.placeNew(d, m.name); return }
            for (const o of d) if (o.mirror === m.name) o.mirror = target                   // screens that copied this one copy the source
            m.mirror = target
            L.repair(d, target)
        })
    }
    function custom(w, h, hz) { setRes(w + "x" + h, Math.round(hz * 100) / 100) }
    function picked(kind, value) {
        if (kind === "res") { const p = String(value).split("@"); setRes(p[0], p[1] ? parseFloat(p[1]) : undefined) }
        else if (kind === "rate") setRate(value)
    }
    function pickRes() {
        const own = (cur.custom || []).map(c => ({ label: c.replace("x", " × ").replace(/@([\d.]+)$/, (x, r) => "   " + L.rateLabel(parseFloat(r))) + "   (yours)", value: c }))
        const list = L.resolutions(cur).map((r, i) => ({ label: r.replace("x", " × ") + (i === 0 ? "   (native)" : ""), value: r }))
        pickRequested("res", "Resolution", list.slice(0, 1).concat(own, list.slice(1)), "")
    }
    function pickRate() {
        const res = cur.w + "x" + cur.h
        pickRequested("rate", "Refresh rate", L.rates(cur, res).map(r => ({ label: L.rateLabel(r), value: r })), "")
    }
    readonly property string curRes: cur ? cur.w + "x" + cur.h : ""
    readonly property var curRates: cur ? L.rates(cur, curRes) : []
    readonly property var curScales: cur ? L.scaleChoices(cur, cur.w, cur.h) : []
    readonly property real curRec: cur ? L.recommendedScale(cur, cur.w, cur.h) : 1
    readonly property bool curNative: cur ? L.native(cur) === curRes : true
    readonly property bool curListed: cur ? L.listed(cur, curRes) : true
    readonly property bool onlyOne: placedList.length <= 1 && cur !== null && cur.enabled && !cur.mirror

    // =================================================== two or more screens: the quick modes and the map
    UiCard {
        visible: page.screens >= 2 || page.draft.length > 1
        theme: page.theme
        enabled: !page.pending && !page.applying
        opacity: enabled ? 1 : 0.5
        icon: "\uf108"; title: "Screens"
        UiSegment {
            theme: page.theme; current: page.dirty ? "" : page.screenMode
            options: [ { label: "Laptop only", value: "internal" }, { label: "Duplicate", value: "mirror" },
                       { label: "Extend", value: "extend" }, { label: "Other only", value: "external" } ]
            onPicked: v => { page.discard(); page.modeRequested(v) }
        }

        Item {
            id: map
            Layout.fillWidth: true
            implicitHeight: 230
            visible: page.placedList.length > 1
            readonly property var pl: page.placedList
            readonly property real minX: pl.length ? Math.min.apply(null, pl.map(m => m.x)) : 0
            readonly property real minY: pl.length ? Math.min.apply(null, pl.map(m => m.y)) : 0
            readonly property real bw: pl.length ? Math.max.apply(null, pl.map(m => m.x + L.logicalW(m))) - minX : 1
            readonly property real bh: pl.length ? Math.max.apply(null, pl.map(m => m.y + L.logicalH(m))) - minY : 1
            // leave room around the layout so a screen can be dragged to every side
            readonly property real f: Math.min((width - 60) / (bw * (pl.length > 1 ? 1.35 : 1)), (height - 30) / (bh * (pl.length > 1 ? 1.35 : 1)))
            readonly property real ox: (width - bw * f) / 2
            readonly property real oy: (height - bh * f) / 2

            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.18); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.05) }

            Repeater {
                model: map.pl
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool chosen: page.cur !== null && page.cur.name === modelData.name
                    readonly property var copies: page.draft.filter(o => o.mirror === modelData.name)
                    x: map.ox + (modelData.x - map.minX) * map.f
                    y: map.oy + (modelData.y - map.minY) * map.f
                    width: Math.max(24, L.logicalW(modelData) * map.f - 2)
                    height: Math.max(18, L.logicalH(modelData) * map.f - 2)
                    z: dragArea.drag.active ? 10 : (chosen ? 2 : 1)
                    color: dragArea.drag.active ? Qt.alpha(Qt.tint(page.theme.bg, Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.3)), 0.92)
                         : chosen ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                    border.width: chosen ? 2 : 1
                    border.color: chosen ? page.theme.icon : Qt.rgba(1, 1, 1, 0.22)
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        spacing: 2
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: L.nice(page.draft, tile.modelData)
                            color: page.theme.bright; font.bold: true
                            font.family: page.theme.font; font.pixelSize: page.theme.size - 1
                        }
                        Text {
                            visible: tile.height > 54
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: tile.modelData.w + "×" + tile.modelData.h + "  ·  " + L.pct(tile.modelData.scale)
                            color: page.theme.dim
                            font.family: page.theme.font; font.pixelSize: page.theme.size - 4
                        }
                        Text {
                            visible: tile.copies.length > 0 && tile.height > 72
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: "also on " + tile.copies.map(o => L.nice(page.draft, o)).join(", ")
                            color: page.theme.icon
                            font.family: page.theme.font; font.pixelSize: page.theme.size - 4
                        }
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        cursorShape: page.placedList.length > 1 ? (dragArea.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                        drag.target: page.placedList.length > 1 ? tile : null
                        drag.threshold: 4
                        property real sx: 0
                        property real sy: 0
                        onPressed: { page.sel = tile.modelData.name; sx = tile.x; sy = tile.y }
                        onReleased: {
                            if (Math.abs(tile.x - sx) < 3 && Math.abs(tile.y - sy) < 3) return
                            const px = Math.round((tile.x - map.ox) / map.f + map.minX)
                            const py = Math.round((tile.y - map.oy) / map.f + map.minY)
                            const name = tile.modelData.name
                            page.edit(d => { L.snap(d, name, px, py); L.normalize(d) })
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text {
                Layout.fillWidth: true; wrapMode: Text.Wrap
                text: page.problem !== "" ? "\uf071  " + page.problem : (page.placedList.length > 1 ? "Drag a screen to move it." : "")
                color: page.problem !== "" ? page.theme.yellow : page.theme.dim
                font.family: page.theme.font; font.pixelSize: page.theme.size - 2
            }
            UiButton { visible: page.problem !== "" && page.placedList.length > 0; theme: page.theme; text: "Fix"; kind: "primary"
                       onClicked: page.edit(d => L.repair(d, page.sel)) }
            UiButton { theme: page.theme; text: "Identify"; onClicked: page.identifyRequested() }
        }
    }

    // =================================================== Apply / Keep (at the bottom of the Settings window)
    Rectangle {
        parent: page.barHost ? page.barHost : page
        visible: page.visible && page.barShown
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 62
        readonly property bool failed: !page.dirty && !page.pending && !page.applying
        readonly property color tone: page.pending ? page.theme.yellow : (failed ? page.theme.red : page.theme.icon)
        color: Qt.alpha(Qt.tint(page.theme.bg, Qt.rgba(tone.r, tone.g, tone.b, 0.14)), 1)
        Rectangle { width: parent.width; height: 2; color: parent.tone; opacity: page.pending ? 0.25 : 1 }
        Rectangle {                                                    // the time that is left
            visible: page.pending
            height: 2; color: parent.tone
            width: parent.width * page.pendingLeft / 15
            Behavior on width { enabled: page.theme.motion; NumberAnimation { duration: 1000 } }
        }
        MouseArea { anchors.fill: parent }
        RowLayout {
            anchors { fill: parent; leftMargin: 32; rightMargin: 24 }
            spacing: 10
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
                color: page.theme.bright
                text: page.applying ? "Applying..."
                      : page.pending ? "Keep these settings?  Going back in " + page.pendingLeft + " s"
                      : page.dirty ? (page.problem !== "" ? page.problem : "Changes not applied yet")
                      : L.niceText(page.draft, page.message)
                font.family: page.theme.font; font.pixelSize: page.theme.size
            }
            UiButton { visible: page.pending; theme: page.theme; text: "Go back"; onClicked: page.revertRequested() }
            UiButton { visible: page.pending; theme: page.theme; text: "Keep"; kind: "primary"; onClicked: page.keepRequested() }
            UiButton { visible: page.dirty && !page.pending && !page.applying; theme: page.theme; text: "Discard"; onClicked: page.discard() }
            UiButton { visible: page.dirty && !page.pending && !page.applying; theme: page.theme; text: "Apply"; kind: "primary"; active: page.problem === ""
                       onClicked: page.apply() }
            UiButton { visible: parent.parent.failed; theme: page.theme; text: "OK"; onClicked: page.hushed = true }
        }
    }

    // =================================================== the selected screen
    UiCard {
        visible: page.cur !== null
        theme: page.theme
        icon: page.cur && page.cur.internal ? "" : ""
        title: page.cur ? (page.cur.internal ? "Laptop screen" : L.nice(page.draft, page.cur)) : ""
        subtitle: page.cur ? [page.cur.name, L.inches(page.cur) > 0 ? L.inches(page.cur) + " inch" : ""]
                             .filter(s => s !== "").join("  ·  ") : ""
        enabled: !page.pending && !page.applying
        opacity: enabled ? 1 : 0.5

        UiSegment {                                   // which screen (also the ones that are off)
            visible: page.draft.length > 1
            theme: page.theme; current: page.cur ? page.cur.name : ""
            options: page.draft.map(m => ({ label: L.nice(page.draft, m), value: m.name }))
            onPicked: v => page.sel = v
        }

        UiRow {
            visible: page.draft.length > 1
            theme: page.theme; title: "Use this screen"
            subtitle: page.cur && !page.cur.enabled && page.cur.internal ? "Comes back on after a restart." : ""
            Toggle { theme: page.theme; on: page.cur ? page.cur.enabled : false
                     opacity: page.onlyOne ? 0.4 : 1
                     onToggled: if (!page.onlyOne) page.setEnabled(!page.cur.enabled) }
        }

        ColumnLayout {
            visible: page.cur !== null && page.cur.enabled
            Layout.fillWidth: true; spacing: 12

            UiRow {
                theme: page.theme; title: "Resolution"
                subtitle: page.curNative ? "" : (page.curListed ? "Native: " : "Custom. Native: ") + (page.cur ? L.native(page.cur).replace("x", " × ") : "")
                UiButton {
                    theme: page.theme; icon: "\uf078"
                    text: page.curRes.replace("x", " × ") + (page.curNative ? "  (native)" : "")
                    onClicked: page.pickRes()
                }
                UiButton { theme: page.theme; text: "Custom"; kind: page.customOpen ? "primary" : "secondary"; onClicked: page.customOpen = !page.customOpen }
            }
            // ---- your own resolution: type it or click a common one
            Rectangle {
                id: cust
                visible: page.customOpen && page.cur !== null
                Layout.fillWidth: true; implicitHeight: custCol.implicitHeight + 28
                color: Qt.rgba(1, 1, 1, 0.04); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                property bool tried: false
                readonly property int vw: parseInt(cw.text) || 0
                readonly property int vh: parseInt(ch.text) || 0
                readonly property real vr: parseFloat(cr.text.replace(",", ".")) || 0
                readonly property string wrong: page.cur ? L.checkCustom(page.cur, vw, vh, vr) : ""
                function fill(w, h, hz) { cw.text = String(w); ch.text = String(h); cr.text = String(Math.round(hz * 100) / 100); tried = false }
                function use() { tried = true; if (wrong === "") { page.custom(vw, vh, vr); tried = false } }
                onVisibleChanged: if (visible) { fill(page.cur.w, page.cur.h, Math.round(page.cur.rate)); cw.focusInput(); cw.selectAll() }
                ColumnLayout {
                    id: custCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                    spacing: 12
                    RowLayout {
                        spacing: 8
                        component Cap: Text { color: page.theme.dim; font.family: page.theme.font; font.pixelSize: page.theme.size - 1 }
                        UiInput { id: cw; theme: page.theme; implicitWidth: 76; maxLength: 4; digits: true; placeholder: "Width"; onAccepted: cust.use(); onNext: { ch.focusInput(); ch.selectAll() } }
                        Cap { text: "×" }
                        UiInput { id: ch; theme: page.theme; implicitWidth: 76; maxLength: 4; digits: true; placeholder: "Height"; onAccepted: cust.use(); onNext: { cr.focusInput(); cr.selectAll() } }
                        Cap { text: "at" }
                        UiInput { id: cr; theme: page.theme; implicitWidth: 70; maxLength: 6; placeholder: "60"; onAccepted: cust.use(); onNext: { cw.focusInput(); cw.selectAll() } }
                        Cap { text: "Hz" }
                        UiButton { theme: page.theme; text: "Use"; kind: "primary"; onClicked: cust.use() }
                    }
                    Text {
                        visible: cust.tried && cust.wrong !== ""
                        text: cust.wrong; color: page.theme.red
                        font.family: page.theme.font; font.pixelSize: page.theme.size - 1
                    }
                    Flow {
                        Layout.fillWidth: true; spacing: 6
                        Repeater {
                            model: page.cur ? L.suggestions(page.cur) : []
                            delegate: UiButton {
                                required property string modelData
                                theme: page.theme; text: modelData.replace("x", " × "); implicitHeight: 28
                                onClicked: { const p = modelData.split("x"); cust.fill(p[0], p[1], cust.vr || 60); cust.use() }
                            }
                        }
                    }
                    Repeater {                                         // the ones you kept before
                        model: page.cur ? (page.cur.custom || []) : []
                        delegate: RowLayout {
                            id: own
                            required property string modelData
                            readonly property var p: modelData.split(/[x@]/)
                            spacing: 8
                            UiButton { theme: page.theme; implicitHeight: 28; text: own.p[0] + " × " + own.p[1] + "   " + L.rateLabel(parseFloat(own.p[2]))
                                       onClicked: page.custom(parseInt(own.p[0]), parseInt(own.p[1]), parseFloat(own.p[2])) }
                            UiButton { theme: page.theme; kind: "ghost"; implicitHeight: 28; text: "Remove"; onClicked: page.forgetRequested(page.cur.name, own.modelData) }
                        }
                    }
                }
            }
            UiRow {
                visible: page.curListed
                theme: page.theme; title: "Refresh rate"
                UiSegment {
                    visible: page.curRates.length <= 5
                    theme: page.theme; current: page.cur ? page.cur.rate : 0
                    options: page.curRates.map(r => ({ label: L.rateLabel(r), value: r }))
                    onPicked: v => page.setRate(v)
                }
                UiButton {
                    visible: page.curRates.length > 5
                    theme: page.theme; icon: "\uf078"; text: page.cur ? L.rateLabel(page.cur.rate) : ""
                    onClicked: page.pickRate()
                }
            }
            UiRow {
                visible: page.cur !== null && !page.cur.mirror          // a copy shows the other screen's picture
                theme: page.theme; title: "Scale"
                subtitle: "Recommended: " + L.pct(page.curRec)
                UiSegment {
                    theme: page.theme; current: page.cur ? page.cur.scale : 1
                    options: page.curScales.map(s => ({ label: L.pct(s), value: s }))
                    onPicked: v => page.setScale(v)
                }
            }
            UiRow {
                visible: page.cur !== null && !page.cur.mirror          // a copy shows the other screen's picture
                theme: page.theme; title: "Rotation"
                UiSegment {
                    theme: page.theme; current: page.cur ? page.cur.transform : 0
                    options: [ { label: "Normal", value: 0 }, { label: "90°", value: 1 }, { label: "180°", value: 2 }, { label: "270°", value: 3 } ]
                    onPicked: v => page.setTransform(v)
                }
            }
            UiRow {
                id: mirrorRow
                readonly property var targets: page.cur ? page.placedList.filter(m => m.name !== page.cur.name) : []
                visible: targets.length > 0 || (page.cur && page.cur.mirror !== "")
                theme: page.theme; title: "Duplicate"
                UiSegment {
                    theme: page.theme; current: page.cur ? page.cur.mirror : ""
                    options: [ { label: "Off", value: "" } ].concat(mirrorRow.targets.map(m => ({ label: L.nice(page.draft, m), value: m.name })))
                    onPicked: v => page.setMirror(v)
                }
            }

            // ---- Advanced
            Rectangle {
                Layout.fillWidth: true; implicitHeight: 34; color: "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (page.more ? "" : "") + "   Advanced"
                    color: moreArea.containsMouse ? page.theme.bright : page.theme.icon
                    font.family: page.theme.font; font.pixelSize: page.theme.size - 1
                }
                MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.more = !page.more }
            }
            ColumnLayout {
                visible: page.more
                Layout.fillWidth: true; spacing: 12
                UiRow {
                    theme: page.theme; title: "Adaptive sync"; subtitle: "VRR, FreeSync, G-Sync"
                    UiSegment {
                        theme: page.theme; current: page.cur && page.cur.vrr !== null && page.cur.vrr !== undefined ? page.cur.vrr : 0
                        options: [ { label: "Off", value: 0 }, { label: "Games", value: 3 },
                                   { label: "Full screen", value: 2 }, { label: "Always", value: 1 } ]
                        onPicked: v => page.edit((d, m) => { m.vrr = v })
                    }
                }
                UiRow {
                    theme: page.theme; title: "Colour depth"
                    UiSegment {
                        theme: page.theme; current: page.cur ? page.cur.bitdepth : 8
                        options: [ { label: "8-bit", value: 8 }, { label: "10-bit", value: 10 } ]
                        onPicked: v => page.edit((d, m) => { m.bitdepth = v; if (v === 8 && (m.cm === "hdr" || m.cm === "hdredid")) m.cm = "" })
                    }
                }
                UiRow {
                    theme: page.theme; title: "Colour mode"
                    subtitle: page.cur && page.cur.cm === "hdr" ? "HDR is still experimental in Hyprland." : ""
                    UiSegment {
                        theme: page.theme; current: page.cur ? page.cur.cm : ""
                        options: [ { label: "Standard", value: "" }, { label: "Auto", value: "auto" }, { label: "Wide", value: "wide" }, { label: "HDR", value: "hdr" } ]
                        onPicked: v => page.edit((d, m) => { m.cm = v; if (v === "hdr") m.bitdepth = 10 })
                    }
                }
            }
        }
    }
    UiButton { theme: page.theme; kind: "ghost"; icon: "\uf0e2"; text: "Reset display settings"; active: !page.pending && !page.applying
               onClicked: { page.discard(); page.resetRequested() } }
}
