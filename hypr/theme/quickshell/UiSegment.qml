// UiSegment.qml - pick one of a few options (a segmented control).
// options: [ { label: "100%", value: 1 }, ... ]     current: the value that is selected     picked(value) when you click
import QtQuick

Rectangle {
    id: s
    required property var theme
    property var options: []
    property var current: ""
    signal picked(var value)

    implicitWidth: row.implicitWidth + 4
    implicitHeight: 34
    color: Qt.rgba(0, 0, 0, 0.25)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)

    // the highlight slides from one option to the other (it is simply there when the page opens)
    readonly property int at: { for (let i = 0; i < options.length; i++) if (String(options[i].value) === String(current)) return i; return -1 }
    property bool ready: false
    Timer { interval: 60; running: s.visible && !s.ready; onTriggered: s.ready = true }
    onVisibleChanged: if (!visible) ready = false
    Rectangle {
        readonly property Item seg: { rep.count; return s.at >= 0 ? rep.itemAt(s.at) : null }
        visible: seg !== null
        x: seg ? row.x + seg.x : 0; y: row.y; width: seg ? seg.width : 0; height: 28
        color: s.theme.icon
        Behavior on x { enabled: s.ready && s.theme.motion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on width { enabled: s.ready && s.theme.motion; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            id: rep
            model: s.options
            delegate: Rectangle {
                id: seg
                required property var modelData
                readonly property bool sel: String(modelData.value) === String(s.current)
                width: lbl.implicitWidth + 22; height: 28
                color: sel ? "transparent" : (area.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                Behavior on color { ColorAnimation { duration: 90 } }
                Text {
                    id: lbl
                    anchors.centerIn: parent
                    text: seg.modelData.label
                    color: seg.sel ? s.theme.bg : (area.containsMouse ? s.theme.bright : s.theme.fg); font.bold: seg.sel
                    Behavior on color { ColorAnimation { duration: 120 } }
                    font.family: s.theme.font; font.pixelSize: s.theme.size - 1
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.picked(seg.modelData.value) }
            }
        }
    }
}
