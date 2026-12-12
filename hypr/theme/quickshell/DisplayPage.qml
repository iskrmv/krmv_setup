// DisplayPage.qml - Settings > Display: the screens. You change a DRAFT (nothing happens yet), press Apply, and then have
// 15 seconds to keep it; if you do nothing (black screen?) the old settings come back by themselves.
//   - a map of your screens: drag one to move it, the edges snap together (no gaps, no overlaps)
//   - the screen you clicked: on/off, resolution, refresh rate, scale (only values Hyprland accepts), rotation, mirror
//   - "More": adaptive sync (VRR), 10-bit colour, colour mode (HDR), a custom resolution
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
    property var picker: null                 // the PickerDialog of the Settings window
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
    readonly property color accent: theme.icon           // as a colour (theme colours can be plain strings)
    readonly property var cur: { const m = L.byName(draft, sel); return m ? m : (draft.length ? draft[0] : null) }
    readonly property var placedList: L.placed(draft)
    readonly property string problem: L.problem(draft)

    onMonitorsChanged: if (!dirty) load()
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
    function custom(text) {
        const v = text.trim()
        const r = /^(\d{3,5})x(\d{3,5})(@(\d+(\.\d+)?))?$/.exec(v)
        if (!r) return false
        setRes(r[1] + "x" + r[2], r[4] ? Math.round(parseFloat(r[4]) * 100) / 100 : cur.rate)
        return true
    }
    function picked(kind, value) {
        if (kind === "res") setRes(value)
        else if (kind === "rate") setRate(value)
    }
    function pickRes() {
        const list = L.resolutions(cur)
        pickRequested("res", "Resolution of " + cur.name, list.map((r, i) => ({ label: r.replace("x", " × ") + (i === 0 ? "   (native)" : ""), value: r })),
                      "The first one is the screen's own (sharpest). Type to search, e.g. 1440.")
    }
    function pickRate() {
        const res = cur.w + "x" + cur.h
        pickRequested("rate", "Refresh rate at " + res, L.rates(cur, res).map(r => ({ label: L.rateLabel(r), value: r })), "Higher = smoother.")
    }
    readonly property string curRes: cur ? cur.w + "x" + cur.h : ""
    readonly property var curRates: cur ? L.rates(cur, curRes) : []
    readonly property var curScales: cur ? L.scaleChoices(cur, cur.w, cur.h) : []
    readonly property real curRec: cur ? L.recommendedScale(cur, cur.w, cur.h) : 1
    readonly property bool curNative: cur ? L.resolutions(cur)[0] === curRes : true
    readonly property bool onlyOne: placedList.length <= 1 && cur !== null && cur.enabled && !cur.mirror

    // =================================================== Screen mode (the Fn display key)
    UiCard {
        visible: page.screens >= 2
        theme: page.theme
        enabled: !page.pending
        opacity: page.pending ? 0.5 : 1
        icon: ""; title: "Screen mode"
        subtitle: "The quick choice, like Windows + P. The Fn display key (and SUPER + P) goes through these in turn."
        UiSegment {
            theme: page.theme; current: page.screenMode
            options: [ { label: "Laptop only", value: "internal" }, { label: "Duplicate", value: "mirror" },
                       { label: "Extend", value: "extend" }, { label: "Other only", value: "external" } ]
            onPicked: v => { page.dirty = false; page.modeRequested(v) }
        }
    }

    // =================================================== the map
    UiCard {
        theme: page.theme
        icon: ""; title: page.draft.length > 1 ? "Arrange your screens" : "Your screen"
        subtitle: page.placedList.length > 1 ? "Drag a screen to where it stands on your desk. The edges snap together, so the mouse always gets across. Click a screen to change it below."
                : "Click it to change it below."

        Item {
            id: map
            Layout.fillWidth: true
            implicitHeight: 230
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
                    color: chosen ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                    border.width: chosen ? 2 : 1
                    border.color: chosen ? page.theme.icon : Qt.rgba(1, 1, 1, 0.22)
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        spacing: 2
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: (tile.modelData.internal ? "  " : "") + tile.modelData.name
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
                            text: "also on " + tile.copies.map(o => o.name).join(", ")
                            color: page.theme.icon
                            font.family: page.theme.font; font.pixelSize: page.theme.size - 4
                        }
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        cursorShape: page.placedList.length > 1 ? (dragArea.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                        enabled: !page.pending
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

        // screens that are off or copy another one (they are not on the map)
        Flow {
            visible: page.draft.some(m => !m.enabled || m.mirror)
            Layout.fillWidth: true; spacing: 8
            Repeater {
                model: page.draft.filter(m => !m.enabled || m.mirror)
                delegate: UiButton {
                    required property var modelData
                    theme: page.theme
                    icon: modelData.enabled ? "" : ""
                    kind: page.cur && page.cur.name === modelData.name ? "primary" : "secondary"
                    text: modelData.name + (modelData.enabled ? "  copies " + modelData.mirror : "  is off")
                    onClicked: page.sel = modelData.name
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text {
                Layout.fillWidth: true; wrapMode: Text.Wrap
                visible: page.problem !== ""
                text: "  " + page.problem
                color: page.theme.yellow
                font.family: page.theme.font; font.pixelSize: page.theme.size - 2
            }
            Item { Layout.fillWidth: true; visible: page.problem === "" }
            UiButton { visible: page.problem !== "" && page.placedList.length > 0; theme: page.theme; text: "Fix it"; kind: "primary"
                       onClicked: page.edit(d => L.repair(d, page.sel)) }
            UiButton { visible: page.draft.length > 1; theme: page.theme; icon: ""; text: "Identify"; onClicked: page.identifyRequested() }
            UiButton { theme: page.theme; icon: ""; text: "Reset all"; active: !page.pending; onClicked: { page.dirty = false; page.resetRequested() } }
        }
    }

    // =================================================== Apply / Keep bar
    Rectangle {
        visible: page.dirty || page.pending || page.message !== ""
        Layout.fillWidth: true; implicitHeight: 54
        readonly property color tone: page.pending ? page.theme.yellow : (page.message !== "" && !page.dirty ? page.theme.red : page.theme.icon)
        color: Qt.rgba(tone.r, tone.g, tone.b, 0.12)
        border.width: 1; border.color: tone
        RowLayout {
            anchors { fill: parent; leftMargin: 16; rightMargin: 12 }
            spacing: 10
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: page.theme.bright
                text: page.pending ? "Keep these display settings?  Going back in " + page.pendingLeft + " s"
                      : page.dirty ? (page.problem !== "" ? "Fix the layout first (see above)." : "Changes are not applied yet.")
                      : "Hyprland did not accept it: " + page.message
                font.family: page.theme.font; font.pixelSize: page.theme.size
            }
            UiButton { visible: page.pending; theme: page.theme; text: "Go back"; onClicked: page.revertRequested() }
            UiButton { visible: page.pending; theme: page.theme; text: "Keep"; kind: "primary"; onClicked: page.keepRequested() }
            UiButton { visible: !page.pending && page.dirty; theme: page.theme; text: "Discard"; onClicked: page.discard() }
            UiButton { visible: !page.pending && page.dirty; theme: page.theme; text: "Apply"; kind: "primary"; active: page.problem === ""
                       onClicked: page.apply() }
        }
    }

    // =================================================== the selected screen
    UiCard {
        visible: page.cur !== null
        theme: page.theme
        icon: page.cur && page.cur.internal ? "" : ""
        title: page.cur ? (page.cur.desc !== "" ? page.cur.desc : page.cur.name) : ""
        subtitle: page.cur ? [page.cur.name, page.cur.internal ? "built-in" : "", L.inches(page.cur) > 0 ? L.inches(page.cur) + " inch" : ""]
                             .filter(s => s !== "").join("  ·  ") : ""
        enabled: !page.pending
        opacity: page.pending ? 0.5 : 1

        UiSegment {                                   // which screen (also the ones that are off)
            visible: page.draft.length > 1
            theme: page.theme; current: page.cur ? page.cur.name : ""
            options: page.draft.map(m => ({ label: (m.internal ? "  " : "") + m.name, value: m.name }))
            onPicked: v => page.sel = v
        }

        UiRow {
            visible: page.draft.length > 1
            theme: page.theme; title: "Use this screen"
            subtitle: page.onlyOne ? "This is the only screen that is on." : (page.cur && page.cur.internal ? "Off = only the other screen(s). After a restart the laptop screen is on again (safe when undocked)." : "")
            Toggle { theme: page.theme; on: page.cur ? page.cur.enabled : false
                     opacity: page.onlyOne ? 0.4 : 1
                     onToggled: if (!page.onlyOne) page.setEnabled(!page.cur.enabled) }
        }

        ColumnLayout {
            visible: page.cur !== null && page.cur.enabled
            Layout.fillWidth: true; spacing: 12

            UiRow {
                theme: page.theme; title: "Resolution"
                subtitle: page.curNative ? "The screen's own resolution: the sharpest picture." : "Not the screen's own resolution: the picture can look a bit soft."
                UiButton {
                    theme: page.theme; icon: ""
                    text: page.curRes.replace("x", " × ") + (page.curNative ? "  (native)" : "")
                    onClicked: page.pickRes()
                }
            }
            UiRow {
                theme: page.theme; title: "Refresh rate"; subtitle: "Higher = smoother motion."
                UiSegment {
                    visible: page.curRates.length <= 5
                    theme: page.theme; current: page.cur ? page.cur.rate : 0
                    options: page.curRates.map(r => ({ label: L.rateLabel(r), value: r }))
                    onPicked: v => page.setRate(v)
                }
                UiButton {
                    visible: page.curRates.length > 5
                    theme: page.theme; icon: ""; text: page.cur ? L.rateLabel(page.cur.rate) : ""
                    onClicked: page.pickRate()
                }
            }
            UiRow {
                visible: page.cur !== null && !page.cur.mirror          // a copy shows the other screen's picture
                theme: page.theme; title: "Scale"
                subtitle: "Size of text and icons. Recommended for this screen: " + L.pct(page.curRec) + ". Only sizes that stay pin-sharp are offered."
                UiSegment {
                    theme: page.theme; current: page.cur ? page.cur.scale : 1
                    options: page.curScales.map(s => ({ label: (Math.abs(s - page.curRec) < 0.001 ? "★ " : "") + (Math.round(s * 1000) / 10) + "%", value: s }))
                    onPicked: v => page.setScale(v)
                }
            }
            UiRow {
                visible: page.cur !== null && !page.cur.mirror          // a copy shows the other screen's picture
                theme: page.theme; title: "Rotation"; subtitle: "For a screen standing on its side."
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
                theme: page.theme; title: "Show the same picture as"
                subtitle: "Duplicate another screen, e.g. for a projector."
                UiSegment {
                    theme: page.theme; current: page.cur ? page.cur.mirror : ""
                    options: [ { label: "Nothing", value: "" } ].concat(mirrorRow.targets.map(m => ({ label: m.name, value: m.name })))
                    onPicked: v => page.setMirror(v)
                }
            }

            // ---- More
            Rectangle {
                Layout.fillWidth: true; implicitHeight: 34; color: "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (page.more ? "" : "") + "   More: adaptive sync, colours, custom resolution"
                    color: moreArea.containsMouse ? page.theme.bright : page.theme.icon
                    font.family: page.theme.font; font.pixelSize: page.theme.size - 1
                }
                MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.more = !page.more }
            }
            ColumnLayout {
                visible: page.more
                Layout.fillWidth: true; spacing: 12
                UiRow {
                    theme: page.theme; title: "Adaptive sync (VRR / FreeSync / G-Sync)"
                    subtitle: "Smooth games without tearing. \"Games\" turns it on only for full-screen games and videos (safest). Default = Hyprland's setting."
                    UiSegment {
                        theme: page.theme; current: page.cur && page.cur.vrr !== null && page.cur.vrr !== undefined ? page.cur.vrr : ""
                        options: [ { label: "Default", value: "" }, { label: "Off", value: 0 }, { label: "Games", value: 3 },
                                   { label: "Full screen", value: 2 }, { label: "Always", value: 1 } ]
                        onPicked: v => page.edit((d, m) => { m.vrr = v === "" ? null : v })
                    }
                }
                UiRow {
                    theme: page.theme; title: "Colour depth"
                    subtitle: "10-bit: smoother gradients if the screen supports it. Some screen recorders do not like it."
                    UiSegment {
                        theme: page.theme; current: page.cur ? page.cur.bitdepth : 8
                        options: [ { label: "8-bit", value: 8 }, { label: "10-bit", value: 10 } ]
                        onPicked: v => page.edit((d, m) => { m.bitdepth = v; if (v === 8 && (m.cm === "hdr" || m.cm === "hdredid")) m.cm = "" })
                    }
                }
                UiRow {
                    theme: page.theme; title: "Colour mode"
                    subtitle: page.cur && page.cur.cm === "hdr" ? "HDR is experimental in Hyprland: if colours look washed out, go back to Standard."
                              : "Standard (sRGB) is right for almost every screen. Wide = wide-gamut screens."
                    UiSegment {
                        theme: page.theme; current: page.cur ? page.cur.cm : ""
                        options: [ { label: "Standard", value: "" }, { label: "Auto", value: "auto" }, { label: "Wide", value: "wide" }, { label: "HDR", value: "hdr" } ]
                        onPicked: v => page.edit((d, m) => { m.cm = v; if (v === "hdr") m.bitdepth = 10 })
                    }
                }
                UiRow {
                    theme: page.theme; title: "Custom resolution"; subtitle: "Width x height, optionally @ refresh rate. Not every screen accepts every size."
                    UiInput { id: customRes; theme: page.theme; placeholder: "1440x1080@60"; implicitWidth: 190
                              onAccepted: if (page.custom(text)) text = "" }
                    UiButton { theme: page.theme; text: "Use it"; onClicked: if (page.custom(customRes.text)) customRes.text = "" }
                }
            }
        }
    }
}
