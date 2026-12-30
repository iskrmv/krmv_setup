// ClockPanel.qml - the clock app: Alarm, Timer, Stopwatch and Reminders. Opens under the bar's clock (click it, SUPER + C,
// or "Clock" in the app launcher). FIXED size, so switching tabs never moves anything. Click outside or press Esc to close.
// Keys: 1-4 switch tabs. Stopwatch: Space start/stop, L lap, R reset. Timer: Space pause/resume.
// The work (and remembering everything) is done by ClockEngine.qml; the pure helpers are in ClockLogic.js.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "ClockLogic.js" as L

PanelWindow {
    id: panel
    property bool open: false                 // shell.qml: should the panel be shown?
    property bool cut: false                  // another panel takes its place
    required property var theme
    required property var engine
    signal closeRequested()

    property int tab: 0                      // 0 alarm, 1 timer, 2 stopwatch, 3 reminders
    property string message: ""
    property bool messageOk: false           // green-ish (done) or red (problem)
    property var addDays: []                 // days of the alarm being made / edited (empty = once)
    property real editId: -1                 // the alarm being edited (-1 = a new one)
    property var noteMonth: new Date()
    property var noteSelected: new Date()
    // the timer picker: hours / minutes / seconds
    property int pickH: 0
    property int pickM: 5
    property int pickS: 0

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June",
                                       "July", "August", "September", "October", "November", "December"]

    anchors { top: true }
    margins { top: 38 }
    exclusionMode: ExclusionMode.Ignore
    focusable: open                           // while it fades out the keyboard is already back in your window
    WlrLayershell.namespace: "krmv-ui"         // drawn and animated here: Hyprland adds no second animation (conf/rules.lua)
    visible: rev.alive
    Reveal { id: rev; motion: panel.theme.motion; open: panel.open; cut: panel.cut }
    implicitWidth: 460
    implicitHeight: 600
    color: "transparent"

    HyprlandFocusGrab { windows: [panel]; active: panel.open; onCleared: panel.closeRequested() }
    onOpenChanged: if (open) { message = ""; keys.forceActiveFocus() }

    function tabBusy(i) {
        return i === 0 ? engine.alarms.some(a => a.enabled) || engine.snoozeAt > 0
             : i === 1 ? engine.timerState !== "idle"
             : i === 2 ? engine.swRunning : false
    }
    function say(text, ok) { message = text; messageOk = ok === true; msgTimer.restart() }
    Timer { id: msgTimer; interval: 5000; onTriggered: panel.message = "" }

    // ---- timer ----
    function startTimer() {
        let sec = pickH * 3600 + pickM * 60 + pickS
        if (customTime.text.trim() !== "") {
            sec = L.parseDuration(customTime.text)
            if (sec <= 0) { say("Type a time like 25, 1:30, 90s or 1h30m"); return }
        }
        if (sec <= 0) { say("Choose a time first"); return }
        engine.startTimer(sec, timerLabel.text.trim())
        customTime.text = ""; timerLabel.text = ""; message = ""
    }
    // ---- alarms ----
    function saveAlarm() {
        if (!engine.saveAlarm(editId, alarmTime.text, alarmLabel.text.trim(), addDays)) { say("Type the time like 7:30, 0730 or 7:30pm"); return }
        say(editId < 0 ? "Alarm added: " + L.normTime(alarmTime.text) : "Alarm saved", true)
        clearAlarmForm()
    }
    function editAlarm(a) {
        editId = a.id; alarmTime.text = a.time; alarmLabel.text = a.label; addDays = (a.days || []).slice()
        alarmTime.focusInput()
    }
    function clearAlarmForm() { editId = -1; alarmTime.text = ""; alarmLabel.text = ""; addDays = [] }
    function toggleDay(d) { const a = addDays.slice(); const i = a.indexOf(d); if (i >= 0) a.splice(i, 1); else a.push(d); addDays = a }
    function setDays(list) { addDays = list.slice() }
    // ---- reminders ----
    function noteCells(d) {
        const y = d.getFullYear(), m = d.getMonth()
        const first = (new Date(y, m, 1).getDay() + 6) % 7
        const n = new Date(y, m + 1, 0).getDate()
        const out = []
        for (let i = 0; i < first; i++) out.push(0)
        for (let i = 1; i <= n; i++) out.push(i)
        while (out.length < 42) out.push(0)                  // always 6 rows: the calendar never changes height
        return out
    }
    function noteDate(day) { return new Date(noteMonth.getFullYear(), noteMonth.getMonth(), day) }
    function shiftMonth(delta) {
        noteMonth = new Date(noteMonth.getFullYear(), noteMonth.getMonth() + delta, 1)
        const last = new Date(noteMonth.getFullYear(), noteMonth.getMonth() + 1, 0).getDate()
        noteSelected = new Date(noteMonth.getFullYear(), noteMonth.getMonth(), Math.min(noteSelected.getDate(), last))
    }
    function goToday() { const t = new Date(); noteMonth = new Date(t.getFullYear(), t.getMonth(), 1); noteSelected = t }
    function addReminder() {
        if (reminderText.text.trim() === "") { say("Type what to remind you about"); return }
        if (!engine.addReminder(engine.noteKey(noteSelected), reminderTime.text, reminderText.text)) { say("Time must look like 14:30 or 2:30pm"); return }
        say("Reminder added for " + engine.noteKey(noteSelected) + " " + L.normTime(reminderTime.text), true)
        reminderText.text = ""; reminderTime.text = ""
    }

    // keyboard: Esc, 1-4, Space, L, R (only when no text box has the keys)
    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) { panel.closeRequested(); ev.accepted = true; return }
            if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_4) { panel.tab = ev.key - Qt.Key_1; ev.accepted = true; return }
            if (panel.tab === 2) {
                if (ev.key === Qt.Key_Space) panel.engine.swToggle()
                else if (ev.key === Qt.Key_L) panel.engine.swLap()
                else if (ev.key === Qt.Key_R && !panel.engine.swRunning) panel.engine.swReset()
                ev.accepted = true
            } else if (panel.tab === 1 && ev.key === Qt.Key_Space && panel.engine.timerState !== "idle") {
                panel.engine.timerState === "running" ? panel.engine.pauseTimer() : panel.engine.resumeTimer(); ev.accepted = true
            }
        }
    }
    Shortcut { sequence: "Escape"; onActivated: panel.closeRequested() }

    // a number that you change with + / -, the mouse wheel, or by typing
    component Spin: ColumnLayout {
        id: sp
        property int value: 0
        property int max: 59
        property string unit: ""
        signal picked(int v)
        spacing: 2
        function set(v) { sp.picked(((v % (sp.max + 1)) + sp.max + 1) % (sp.max + 1)) }
        UiButton { Layout.alignment: Qt.AlignHCenter; theme: panel.theme; kind: "ghost"; text: "▲"; onClicked: sp.set(sp.value + 1) }
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 78; Layout.preferredHeight: 62
            color: Qt.rgba(0, 0, 0, 0.25); border.width: 1; border.color: num.activeFocus ? panel.theme.icon : Qt.rgba(1, 1, 1, 0.12)
            TextInput {
                id: num
                anchors.fill: parent
                horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                text: L.pad(sp.value); maximumLength: 2
                validator: IntValidator { bottom: 0; top: sp.max }
                color: panel.theme.bright; font.bold: true
                font.family: panel.theme.font; font.pixelSize: 34
                onEditingFinished: sp.set(parseInt(text || "0"))
                onActiveFocusChanged: if (activeFocus) selectAll()
            }
            WheelHandler { onWheel: ev => sp.set(sp.value + (ev.angleDelta.y > 0 ? 1 : -1)) }
        }
        UiButton { Layout.alignment: Qt.AlignHCenter; theme: panel.theme; kind: "ghost"; text: "▼"; onClicked: sp.set(sp.value - 1) }
        Text { Layout.alignment: Qt.AlignHCenter; text: sp.unit; color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
    }

    Rectangle {
        anchors.fill: parent
        opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy
        color: panel.theme.surface
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)

        ColumnLayout {
            anchors { fill: parent; margins: 18 }
            spacing: 12

            // ---- header: the time, the date, the next alarm ----
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    spacing: 0
                    Text { text: Qt.formatDateTime(new Date(panel.engine.nowMs), "dddd, d MMMM yyyy"); color: panel.theme.fg
                           font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                    Text {
                        text: panel.engine.snoozeAt > 0 ? "Snoozed until " + L.hhmm(panel.engine.snoozeAt)
                              : (L.nextAlarmText(panel.engine.alarms, new Date(panel.engine.nowMs)) || "No alarm set")
                        color: panel.engine.snoozeAt > 0 ? panel.theme.yellow : panel.theme.dim
                        font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3
                        MouseArea { anchors.fill: parent; enabled: panel.engine.snoozeAt > 0; cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.engine.cancelSnooze() }
                    }
                }
                Item { Layout.fillWidth: true }
                Text { text: Qt.formatDateTime(new Date(panel.engine.nowMs), "HH:mm"); color: panel.theme.icon; font.bold: true
                       font.family: panel.theme.font; font.pixelSize: panel.theme.size + 14 }
                Text { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 4
                       text: Qt.formatDateTime(new Date(panel.engine.nowMs), "ss"); color: panel.theme.dim
                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
            }

            // ---- tabs ----
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 38
                color: Qt.rgba(0, 0, 0, 0.25); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                Rectangle {
                    readonly property Item at: { tabRep.count; return tabRep.itemAt(panel.tab) }
                    x: at ? 2 + at.x : 2; y: 2; width: at ? at.width : 0; height: parent.height - 4
                    color: panel.theme.icon
                    Behavior on x { enabled: panel.theme.motion && rev.v === 1; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
                RowLayout {
                    anchors { fill: parent; margins: 2 }
                    spacing: 2; uniformCellSizes: true
                    Repeater {
                        id: tabRep
                        model: [ { n: "Alarm", i: "", busy: () => panel.engine.alarms.some(a => a.enabled) },
                                 { n: "Timer", i: "", busy: () => panel.engine.timerState !== "idle" },
                                 { n: "Stopwatch", i: "", busy: () => panel.engine.swRunning },
                                 { n: "Reminders", i: "", busy: () => false } ]
                        delegate: Rectangle {
                            id: tabItem
                            required property var modelData
                            required property int index
                            readonly property bool sel: panel.tab === index
                            Layout.fillWidth: true; Layout.fillHeight: true
                            color: sel ? "transparent" : (tabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                            Behavior on color { ColorAnimation { duration: 90 } }
                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                Text { text: tabItem.modelData.i; color: tabItem.sel ? panel.theme.bg : panel.theme.dim
                                       Behavior on color { ColorAnimation { duration: 150 } }
                                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                                Text { text: tabItem.modelData.n; color: tabItem.sel ? panel.theme.bg : panel.theme.fg; font.bold: tabItem.sel
                                       Behavior on color { ColorAnimation { duration: 150 } }
                                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                            }
                            // a small dot: something runs on this tab
                            Rectangle { visible: panel.tabBusy(tabItem.index) && !tabItem.sel; width: 5; height: 5; color: panel.theme.icon
                                        anchors { right: parent.right; top: parent.top; margins: 5 } }
                            MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { panel.tab = tabItem.index; panel.message = ""; keys.forceActiveFocus() } }
                        }
                    }
                }
            }

            // ================= ALARM =================
            ColumnLayout {
                visible: panel.tab === 0
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: 10

                ListView {
                    id: alarmList
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: 4
                    model: panel.engine.alarms
                    boundsBehavior: Flickable.StopAtBounds
                    Text {
                        anchors.centerIn: parent
                        visible: panel.engine.alarms.length === 0
                        text: "No alarms yet. Add one below."; color: panel.theme.dim
                        font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1
                    }
                    delegate: Rectangle {
                        id: aRow
                        required property var modelData
                        readonly property bool editing: panel.editId === modelData.id
                        width: ListView.view.width; height: 56
                        color: editing ? Qt.rgba(1, 1, 1, 0.09) : (rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.035))
                        border.width: 1; border.color: editing ? panel.theme.icon : Qt.rgba(1, 1, 1, 0.08)
                        MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.editAlarm(aRow.modelData) }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                            spacing: 12
                            Text { text: aRow.modelData.time; color: aRow.modelData.enabled ? panel.theme.bright : panel.theme.dim
                                   font.bold: true; font.family: panel.theme.font; font.pixelSize: panel.theme.size + 10 }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 0
                                Text { Layout.fillWidth: true; elide: Text.ElideRight
                                       text: aRow.modelData.label !== "" ? aRow.modelData.label : "Alarm"; color: aRow.modelData.enabled ? panel.theme.fg : panel.theme.dim
                                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                                Text { text: L.daysText(aRow.modelData.days); color: panel.theme.dim
                                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
                            }
                            Toggle { theme: panel.theme; on: aRow.modelData.enabled; onToggled: panel.engine.setAlarmEnabled(aRow.modelData.id, !aRow.modelData.enabled) }
                            Text {
                                text: ""; color: trashArea.containsMouse ? panel.theme.red : panel.theme.dim
                                font.family: panel.theme.font; font.pixelSize: panel.theme.size + 1
                                MouseArea { id: trashArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { if (panel.editId === aRow.modelData.id) panel.clearAlarmForm(); panel.engine.removeAlarm(aRow.modelData.id) } }
                            }
                        }
                    }
                }

                // ---- new / edit ----
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.08) }
                Text { text: panel.editId < 0 ? "New alarm" : "Change alarm"; color: panel.theme.icon; font.bold: true
                       font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    UiInput { id: alarmTime; theme: panel.theme; implicitWidth: 110; maxLength: 8; placeholder: "7:30"; onAccepted: panel.saveAlarm() }
                    UiInput { id: alarmLabel; theme: panel.theme; Layout.fillWidth: true; maxLength: 40; placeholder: "Label (optional)"; onAccepted: panel.saveAlarm() }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 4
                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        delegate: Rectangle {
                            id: dayBtn
                            required property string modelData
                            required property int index
                            readonly property bool on: panel.addDays.indexOf(index + 1) >= 0
                            Layout.preferredWidth: 30; Layout.preferredHeight: 28
                            color: on ? panel.theme.icon : (dArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                            border.width: 1; border.color: on ? panel.theme.icon : panel.theme.muted
                            Text { anchors.centerIn: parent; text: dayBtn.modelData; color: dayBtn.on ? panel.theme.bg : panel.theme.fg
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
                            MouseArea { id: dArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: panel.toggleDay(dayBtn.index + 1) }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    UiButton { theme: panel.theme; kind: "ghost"; text: "Weekdays"; onClicked: panel.setDays([1, 2, 3, 4, 5]) }
                    UiButton { theme: panel.theme; kind: "ghost"; text: "Daily"; onClicked: panel.setDays([1, 2, 3, 4, 5, 6, 7]) }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { Layout.fillWidth: true; text: panel.addDays.length === 0 ? "No day chosen: it rings once." : L.daysText(panel.addDays)
                           color: panel.theme.dim; elide: Text.ElideRight; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
                    UiButton { visible: panel.editId >= 0; theme: panel.theme; text: "Cancel"; onClicked: panel.clearAlarmForm() }
                    UiButton { theme: panel.theme; kind: "primary"; text: panel.editId < 0 ? "Add alarm" : "Save"; onClicked: panel.saveAlarm() }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { text: "Snooze"; color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
                    UiSegment { theme: panel.theme; current: panel.engine.snoozeMin
                                options: [ { label: "5m", value: 5 }, { label: "10m", value: 10 }, { label: "15m", value: 15 } ]
                                onPicked: v => panel.engine.setSnooze(v) }
                    Item { Layout.fillWidth: true }
                    Text { text: "Rings for"; color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3 }
                    UiSegment { theme: panel.theme; current: panel.engine.ringMin
                                options: [ { label: "1m", value: 1 }, { label: "5m", value: 5 }, { label: "10m", value: 10 } ]
                                onPicked: v => panel.engine.setRingMin(v) }
                }
            }

            // ================= TIMER =================
            ColumnLayout {
                visible: panel.tab === 1
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: 12

                // running / paused: the ring
                Item {
                    visible: panel.engine.timerState !== "idle"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 230; Layout.preferredHeight: 230
                    readonly property real frac: panel.engine.timerTotal <= 0 ? 0 : Math.min(1, panel.engine.timerLeft / panel.engine.timerTotal)
                    onFracChanged: ring.requestPaint()
                    Canvas {
                        id: ring
                        anchors.fill: parent
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            const c = width / 2, r = c - 8
                            ctx.lineWidth = 6
                            ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.09)
                            ctx.beginPath(); ctx.arc(c, c, r, 0, Math.PI * 2); ctx.stroke()
                            const f = parent.frac
                            if (f > 0) {
                                ctx.strokeStyle = String(panel.theme.icon)
                                ctx.beginPath(); ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * f); ctx.stroke()
                            }
                        }
                        Component.onCompleted: requestPaint()
                        Connections { target: panel; function onThemeChanged() { ring.requestPaint() } }
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        Text { anchors.horizontalCenter: parent.horizontalCenter; visible: panel.engine.timerLabel !== ""
                               text: panel.engine.timerLabel; color: panel.theme.fg; width: Math.min(implicitWidth, 180); elide: Text.ElideRight
                               font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter
                               text: L.fmtDuration(panel.engine.timerLeft)
                               color: panel.engine.timerState === "running" ? panel.theme.icon : panel.theme.bright
                               font.bold: true; font.family: panel.theme.font; font.pixelSize: 44 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter
                               text: panel.engine.timerState === "running" ? "Ends at " + L.hhmm(panel.engine.timerEndsAt) : "Paused"
                               color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                    }
                }
                RowLayout {
                    visible: panel.engine.timerState !== "idle"
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    UiButton { theme: panel.theme; text: "+1 min"; onClicked: panel.engine.addToTimer(60) }
                    UiButton { theme: panel.theme; kind: "primary"; text: panel.engine.timerState === "running" ? "Pause" : "Resume"
                               onClicked: panel.engine.timerState === "running" ? panel.engine.pauseTimer() : panel.engine.resumeTimer() }
                    UiButton { theme: panel.theme; kind: "danger"; text: "Cancel"; onClicked: panel.engine.resetTimer() }
                }

                // idle: pick a time
                RowLayout {
                    visible: panel.engine.timerState === "idle"
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Spin { value: panel.pickH; max: 23; unit: "hours"; onPicked: v => panel.pickH = v }
                    Text { text: ":"; color: panel.theme.dim; font.pixelSize: 30; Layout.alignment: Qt.AlignVCenter }
                    Spin { value: panel.pickM; max: 59; unit: "minutes"; onPicked: v => panel.pickM = v }
                    Text { text: ":"; color: panel.theme.dim; font.pixelSize: 30; Layout.alignment: Qt.AlignVCenter }
                    Spin { value: panel.pickS; max: 59; unit: "seconds"; onPicked: v => panel.pickS = v }
                }
                Flow {
                    visible: panel.engine.timerState === "idle"
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: [ { t: "1 min", s: 60 }, { t: "3 min", s: 180 }, { t: "5 min", s: 300 }, { t: "10 min", s: 600 },
                                 { t: "15 min", s: 900 }, { t: "25 min", s: 1500 }, { t: "30 min", s: 1800 }, { t: "1 h", s: 3600 } ]
                        delegate: UiButton {
                            required property var modelData
                            theme: panel.theme; text: modelData.t
                            onClicked: { panel.pickH = Math.floor(modelData.s / 3600); panel.pickM = Math.floor(modelData.s % 3600 / 60); panel.pickS = 0; customTime.text = "" }
                        }
                    }
                }
                RowLayout {
                    visible: panel.engine.timerState === "idle"
                    Layout.fillWidth: true; spacing: 8
                    UiInput { id: customTime; theme: panel.theme; implicitWidth: 130; maxLength: 12; placeholder: "or type: 1h30m"; onAccepted: panel.startTimer() }
                    UiInput { id: timerLabel; theme: panel.theme; Layout.fillWidth: true; maxLength: 40; placeholder: "Label (optional): Pasta"; onAccepted: panel.startTimer() }
                }
                UiButton {
                    visible: panel.engine.timerState === "idle"
                    Layout.alignment: Qt.AlignHCenter
                    theme: panel.theme; kind: "primary"; icon: ""; text: "Start"
                    onClicked: panel.startTimer()
                }
                Item { Layout.fillHeight: true }
            }

            // ================= STOPWATCH =================
            ColumnLayout {
                visible: panel.tab === 2
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: 14
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    text: L.fmtStopwatch(panel.engine.swElapsed)
                    color: panel.engine.swRunning ? panel.theme.icon : panel.theme.bright
                    font.bold: true; font.family: panel.theme.font; font.pixelSize: 58
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: panel.engine.laps.length > 0
                    text: "Lap " + (panel.engine.laps.length + 1) + "   " + L.fmtStopwatch(panel.engine.swElapsed - panel.engine.laps[panel.engine.laps.length - 1])
                    color: panel.theme.dim; font.family: panel.theme.font; font.pixelSize: panel.theme.size
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12
                    UiButton { theme: panel.theme; text: panel.engine.swRunning ? "Lap (L)" : "Reset (R)"
                               active: panel.engine.swRunning || panel.engine.swElapsed > 0
                               onClicked: panel.engine.swRunning ? panel.engine.swLap() : panel.engine.swReset() }
                    UiButton { theme: panel.theme; kind: panel.engine.swRunning ? "danger" : "primary"
                               text: panel.engine.swRunning ? "Stop (Space)" : (panel.engine.swElapsed > 0 ? "Resume (Space)" : "Start (Space)")
                               onClicked: panel.engine.swToggle() }
                }
                // laps, newest first; the fastest is green-blue, the slowest red
                ListView {
                    id: lapList
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property var splits: panel.engine.laps.map((t, i) => t - (i > 0 ? panel.engine.laps[i - 1] : 0))
                    readonly property real best: splits.length > 1 ? Math.min.apply(null, splits) : -1
                    readonly property real worst: splits.length > 1 ? Math.max.apply(null, splits) : -1
                    model: panel.engine.laps.length
                    delegate: Rectangle {
                        id: lapRow
                        required property int index
                        readonly property int n: lapList.count - index              // newest first
                        readonly property real split: lapList.splits[n - 1] || 0
                        width: lapList.width; height: 30
                        color: Qt.rgba(1, 1, 1, 0.03)
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            Text { text: "Lap " + lapRow.n; color: panel.theme.dim; Layout.preferredWidth: 80
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                            Text { Layout.fillWidth: true; text: L.fmtStopwatch(lapRow.split)
                                   color: lapRow.split === lapList.best ? panel.theme.icon : (lapRow.split === lapList.worst ? panel.theme.red : panel.theme.fg)
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size }
                            Text { text: L.fmtStopwatch(panel.engine.laps[lapRow.n - 1]); color: panel.theme.dim
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                        }
                    }
                }
            }

            // ================= REMINDERS =================
            ColumnLayout {
                visible: panel.tab === 3
                Layout.fillWidth: true; Layout.fillHeight: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    UiButton { theme: panel.theme; kind: "ghost"; text: "◀"; onClicked: panel.shiftMonth(-1) }
                    Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                           text: panel.monthNames[panel.noteMonth.getMonth()] + " " + panel.noteMonth.getFullYear()
                           color: panel.theme.bright; font.bold: true; font.family: panel.theme.font; font.pixelSize: panel.theme.size }
                    UiButton { theme: panel.theme; kind: "ghost"; text: "▶"; onClicked: panel.shiftMonth(1) }
                    UiButton { theme: panel.theme; kind: "ghost"; text: "Today"; onClicked: panel.goToday() }
                }
                Grid {
                    Layout.alignment: Qt.AlignHCenter
                    columns: 7
                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        delegate: Text {
                            required property string modelData
                            width: 52; height: 18
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: modelData; color: panel.theme.dim
                            font.family: panel.theme.font; font.pixelSize: panel.theme.size - 3
                        }
                    }
                    Repeater {
                        model: panel.noteCells(panel.noteMonth)
                        delegate: Item {
                            id: cell
                            required property int modelData
                            readonly property string key: modelData > 0 ? panel.engine.noteKey(panel.noteDate(modelData)) : ""
                            readonly property bool selected: modelData > 0 && panel.engine.noteKey(panel.noteSelected) === key
                            readonly property bool today: modelData > 0 && panel.engine.noteKey(new Date(panel.engine.nowMs)) === key
                            width: 52; height: 26
                            Rectangle {
                                anchors.centerIn: parent
                                width: 44; height: 23
                                visible: cell.modelData > 0
                                color: cell.selected ? panel.theme.icon : (cArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                                border.width: cell.today && !cell.selected ? 1 : 0
                                border.color: panel.theme.icon
                            }
                            Text {
                                anchors.centerIn: parent
                                text: cell.modelData > 0 ? cell.modelData : ""
                                color: cell.selected ? panel.theme.bg : (cell.today ? panel.theme.icon : panel.theme.fg)
                                font.bold: cell.selected || cell.today
                                font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1
                            }
                            Rectangle {
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
                                width: 4; height: 4
                                visible: cell.modelData > 0 && panel.engine.hasReminder(cell.key)
                                color: cell.selected ? panel.theme.bg : panel.theme.yellow
                            }
                            MouseArea { id: cArea; anchors.fill: parent; enabled: cell.modelData > 0; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: { panel.noteSelected = panel.noteDate(cell.modelData); panel.message = "" } }
                        }
                    }
                }
                Text {
                    text: Qt.formatDate(panel.noteSelected, "dddd, d MMMM")
                    color: panel.theme.icon; font.bold: true
                    font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    clip: true; spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: panel.engine.remindersOn(panel.engine.noteKey(panel.noteSelected))
                    Text { anchors.centerIn: parent; visible: parent.count === 0; text: "Nothing planned for this day"; color: panel.theme.dim
                           font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2 }
                    delegate: Rectangle {
                        id: remRow
                        required property var modelData
                        width: ListView.view.width; height: 30
                        color: Qt.rgba(1, 1, 1, 0.03)
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 10
                            Text { text: remRow.modelData.time; color: remRow.modelData.done ? panel.theme.dim : panel.theme.icon; font.bold: true
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                            Text { Layout.fillWidth: true; text: remRow.modelData.text; elide: Text.ElideRight
                                   color: remRow.modelData.done ? panel.theme.dim : panel.theme.fg; font.strikeout: remRow.modelData.done
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size - 1 }
                            Text { text: ""; color: delArea.containsMouse ? panel.theme.red : panel.theme.dim
                                   font.family: panel.theme.font; font.pixelSize: panel.theme.size
                                   MouseArea { id: delArea; anchors { fill: parent; margins: -5 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                               onClicked: panel.engine.removeReminder(remRow.modelData.id) } }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    UiInput { id: reminderTime; theme: panel.theme; implicitWidth: 96; maxLength: 8; placeholder: "14:30"; onAccepted: reminderText.focusInput() }
                    UiInput { id: reminderText; theme: panel.theme; Layout.fillWidth: true; maxLength: 120; placeholder: "Remind me to ..."; onAccepted: panel.addReminder() }
                    UiButton { theme: panel.theme; kind: "primary"; text: "Add"; onClicked: panel.addReminder() }
                }
            }

            // ---- message line (the same place on every tab) ----
            Text {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                text: panel.message
                color: panel.messageOk ? panel.theme.icon : panel.theme.red
                elide: Text.ElideRight
                font.family: panel.theme.font; font.pixelSize: panel.theme.size - 2
            }
        }
    }
}
