// Clock.qml - bar shows HH:mm only; hover shows a floating popup with seconds, the month and the next reminder.
// The popup stays while the mouse is on it: the wheel changes the month, a click on a day opens it in the clock app.
import QtQuick
import QtQuick.Layouts
import Quickshell

Item {
    id: clock
    required property var theme
    property var engine: null               // ClockEngine, used to mark days with reminders
    property bool suppressPopup: false      // true while the clock app is open
    property string activePopup: ""         // only one popup of the bar is open at a time (see Chip.qml)
    property bool lit: false                // the clock app is open
    signal popupRequested()
    signal clicked()
    signal dayClicked(var date)
    implicitWidth: label.implicitWidth
    implicitHeight: 30

    // our own one-second check (SystemClock could stay on the old minute for up to 30 s after a lock or sleep)
    property date nowDate: new Date()
    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: { const d = new Date(); if (d.getMinutes() !== clock.nowDate.getMinutes() || d.getDate() !== clock.nowDate.getDate() || d.getHours() !== clock.nowDate.getHours()) clock.nowDate = d }
    }
    SystemClock { id: secClock; enabled: rev.alive; precision: SystemClock.Seconds }

    Text {
        id: label
        anchors.centerIn: parent
        text: Qt.formatDateTime(clock.nowDate, "HH:mm")
        color: clock.theme.icon
        font.family: clock.theme.font
        font.pixelSize: clock.theme.size
    }

    Rectangle {
        anchors { fill: parent; leftMargin: -10; rightMargin: -10; topMargin: 3; bottomMargin: 3 }
        color: Qt.rgba(1, 1, 1, clock.lit || area.containsMouse ? 0.08 : 0)
        Behavior on color { ColorAnimation { duration: 110 } }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: clock.clicked() }

    // It closes a moment after the mouse has left both the clock and the popup, so there is time to move from one to the other.
    property bool hoverPopup: false
    property bool showPopup: false
    readonly property bool wantPopup: (area.containsMouse || hoverPopup) && !suppressPopup
    onWantPopupChanged: { if (wantPopup) { popupRequested(); if (!showPopup) grid.goToday(); showPopup = true; leaveTimer.stop() } else leaveTimer.restart() }
    onSuppressPopupChanged: if (suppressPopup) { showPopup = false; hoverPopup = false }
    onActivePopupChanged: if (activePopup !== "" && activePopup !== "clock") { showPopup = false; hoverPopup = false }
    Timer { id: leaveTimer; interval: 250; onTriggered: clock.showPopup = false }
    readonly property var next: engine ? (engine.upcoming(1)[0] || null) : null
    Reveal {
        id: rev
        theme: clock.theme; open: clock.showPopup
        cut: clock.suppressPopup || (clock.activePopup !== "" && clock.activePopup !== "clock")
    }
    PopupWindow {
        visible: rev.alive
        anchor.item: clock
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        implicitWidth: 7 * 36 + 32
        implicitHeight: col.implicitHeight + 32 + 6
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 6
            radius: 0
            color: clock.theme.surface
            border.color: clock.theme.muted
            border.width: 1
            HoverHandler { onHoveredChanged: clock.hoverPopup = hovered }
            opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }

            ColumnLayout {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 6

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDateTime(secClock.date, "HH:mm:ss")
                    color: clock.theme.icon; font.bold: true
                    font.family: clock.theme.font; font.pixelSize: clock.theme.size + 10
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDate(clock.nowDate, "dddd, d MMMM yyyy")
                    color: clock.theme.fg
                    font.family: clock.theme.font; font.pixelSize: clock.theme.size
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: clock.theme.muted; Layout.topMargin: 4; Layout.bottomMargin: 4 }

                CalendarGrid {
                    id: grid
                    Layout.fillWidth: true
                    theme: clock.theme; engine: clock.engine
                    todayKey: key(clock.nowDate)
                    cellW: 36; cellH: 28
                    onPicked: d => clock.dayClicked(d)
                }
                Text {
                    visible: clock.next !== null
                    Layout.fillWidth: true; Layout.topMargin: 4
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    text: clock.next === null ? "" : (clock.next.date === grid.todayKey ? "" : Qt.formatDate(new Date(clock.next.date + "T12:00:00"), "d MMM") + "  ") + clock.next.time + "  " + clock.next.text
                    color: clock.theme.fg
                    font.family: clock.theme.font; font.pixelSize: clock.theme.size - 2
                }
            }
        }
    }
}
