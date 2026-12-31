// CalendarGrid.qml - one month to look at and to click in. Used by the clock app (big) and by the popup of the bar's clock (small).
// The wheel or the arrows change the month, a click on the month's name shows all months of the year.
// The days of the months before and after are shown too (dim); a click on one goes there. A small mark = there is a reminder.
import QtQuick
import QtQuick.Layouts

Item {
    id: cal
    required property var theme
    property var engine: null                              // ClockEngine: which days have reminders
    property string todayKey: ""                           // "2026-12-31"
    property date month: new Date()                        // any day of the month that is shown
    property var selected: null                            // the chosen day, or null
    property int cellW: 60
    property int cellH: 34
    property bool months: false                            // the list of months is shown instead of the days
    signal picked(var date)                                // a day was clicked
    signal opened(var date)                                // ... twice

    readonly property int year: month.getFullYear()
    readonly property int mon: month.getMonth()
    readonly property int lead: (new Date(year, mon, 1).getDay() + 6) % 7                 // days of the month before (a week starts on Monday)
    readonly property var names: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property string selectedKey: selected ? key(selected) : ""
    readonly property bool atToday: todayKey.indexOf(year + "-" + String(mon + 1).padStart(2, "0")) === 0

    function key(d) { return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0") }
    function shift(n) { month = new Date(year, mon + (months ? n * 12 : n), 1) }
    function goToday() { months = false; month = new Date() }

    implicitWidth: 7 * cellW
    implicitHeight: head.height + 6 + days.height

    // one step per notch; a touchpad sends many small ones, they are added up
    property real turned: 0
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: ev => {
            cal.turned += ev.angleDelta.y
            if (Math.abs(cal.turned) < 120) return
            cal.shift(cal.turned > 0 ? -1 : 1); cal.turned = 0
        }
    }

    component Arrow: Rectangle {
        id: arrow
        property string glyph: ""
        signal clicked()
        width: 34; height: 30
        color: arrowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
        Text { anchors.centerIn: parent; text: arrow.glyph; color: arrowArea.containsMouse ? cal.theme.icon : cal.theme.fg
               font.family: cal.theme.font; font.pixelSize: cal.theme.size - 2 }
        MouseArea { id: arrowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: arrow.clicked() }
    }

    Item {
        id: head
        width: parent.width; height: 30
        Arrow { id: prev; glyph: "\uf053"; onClicked: cal.shift(-1) }
        Rectangle {
            anchors.centerIn: parent
            width: title.implicitWidth + 24; height: 30
            color: titleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
            Text { id: title; anchors.centerIn: parent
                   text: cal.months ? String(cal.year) : cal.names[cal.mon] + " " + cal.year
                   color: cal.theme.bright; font.bold: true; font.family: cal.theme.font; font.pixelSize: cal.theme.size }
            MouseArea { id: titleArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cal.months = !cal.months }
        }
        Arrow { id: next; anchors.right: parent.right; glyph: "\uf054"; onClicked: cal.shift(1) }
        Rectangle {                                        // back to this month
            visible: !cal.atToday
            anchors { right: next.left; rightMargin: 2 }
            width: back.implicitWidth + 12; height: 30
            color: backArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
            Text { id: back; anchors.centerIn: parent; text: cal.cellW > 45 ? "Today" : "\uf0e2"; color: cal.theme.icon
                   font.family: cal.theme.font; font.pixelSize: cal.theme.size - 2 }
            MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cal.goToday() }
        }
    }

    // all months of the year
    Grid {
        visible: cal.months
        x: 0; y: head.height + 6
        columns: 3
        Repeater {
            model: 12
            delegate: Item {
                id: mCell
                required property int index
                width: cal.width / 3; height: days.height / 4
                Rectangle {
                    anchors { fill: parent; margins: 3 }
                    readonly property bool now: cal.todayKey.indexOf(cal.year + "-" + String(mCell.index + 1).padStart(2, "0")) === 0
                    color: mCell.index === cal.mon ? cal.theme.icon : (mArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.03))
                    border.width: now ? 1 : 0; border.color: cal.theme.icon
                    Text { anchors.centerIn: parent; text: cal.names[mCell.index].slice(0, 3)
                           color: mCell.index === cal.mon ? cal.theme.bg : cal.theme.fg
                           font.family: cal.theme.font; font.pixelSize: cal.theme.size - 1 }
                }
                MouseArea { id: mArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { cal.month = new Date(cal.year, mCell.index, 1); cal.months = false } }
            }
        }
    }

    // the days: always 6 weeks, so the height never changes
    Column {
        id: days
        opacity: cal.months ? 0 : 1; enabled: !cal.months
        y: head.height + 6
        Row {
            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                delegate: Text {
                    required property string modelData
                    width: cal.cellW; height: 22
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: modelData; color: cal.theme.dim
                    font.family: cal.theme.font; font.pixelSize: cal.theme.size - 3
                }
            }
        }
        Grid {
            columns: 7
            Repeater {
                model: 42
                delegate: Item {
                    id: cell
                    required property int index
                    readonly property date day: new Date(cal.year, cal.mon, 1 - cal.lead + index)
                    readonly property string dayKey: cal.key(day)
                    readonly property bool other: day.getMonth() !== cal.mon
                    readonly property bool isToday: dayKey === cal.todayKey
                    readonly property bool chosen: dayKey === cal.selectedKey
                    readonly property int marks: cal.engine ? Math.min(3, cal.engine.reminderCount[dayKey] || 0) : 0
                    width: cal.cellW; height: cal.cellH
                    Rectangle {
                        anchors { fill: parent; margins: 1 }
                        color: cell.chosen ? cal.theme.icon : (cArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent")
                        border.width: cell.isToday && !cell.chosen ? 1 : 0; border.color: cal.theme.icon
                    }
                    Text {
                        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: cell.marks > 0 ? -2 : 0 }
                        text: cell.day.getDate()
                        color: cell.chosen ? cal.theme.bg : (cell.isToday ? cal.theme.icon : (cell.index % 7 > 4 ? cal.theme.dim : cal.theme.fg))
                        opacity: cell.other && !cell.chosen ? 0.4 : 1
                        font.bold: cell.chosen || cell.isToday
                        font.family: cal.theme.font; font.pixelSize: cal.theme.size - 1
                    }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                        spacing: 2
                        Repeater { model: cell.marks; delegate: Rectangle { width: 4; height: 3; color: cell.chosen ? cal.theme.bg : cal.theme.yellow } }
                    }
                    MouseArea {
                        id: cArea
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { const d = cell.day; if (cell.other) cal.month = d; cal.picked(d) }
                        onDoubleClicked: cal.opened(cell.day)
                    }
                }
            }
        }
    }
}
