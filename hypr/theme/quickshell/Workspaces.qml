// Workspaces.qml - the workspace numbers of the bar. A thin line under the current one slides along when you switch.
import QtQuick

Item {
    id: ws
    required property var theme
    property var model: []                               // Hyprland.workspaces
    property Item current: null
    implicitWidth: row.implicitWidth
    implicitHeight: 32

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: ws.model
            delegate: Item {
                id: cell
                required property var modelData
                readonly property bool sel: modelData.focused === true
                visible: modelData.id > 0                // the special workspaces have negative numbers
                width: visible ? Math.max(26, num.implicitWidth + 14) : 0
                height: ws.height
                onSelChanged: if (sel && visible) ws.current = cell
                Component.onCompleted: if (sel && visible) ws.current = cell
                Component.onDestruction: if (ws.current === cell) ws.current = null

                Rectangle {
                    anchors { fill: parent; topMargin: 4; bottomMargin: 4; leftMargin: 1; rightMargin: 1 }
                    color: Qt.rgba(1, 1, 1, area.containsMouse ? 0.08 : (cell.sel ? 0.05 : 0))
                    Behavior on color { ColorAnimation { duration: 110 } }
                }
                Text {
                    id: num
                    anchors.centerIn: parent
                    text: cell.modelData.id
                    color: cell.sel ? ws.theme.icon : (area.containsMouse ? ws.theme.bright : ws.theme.dim)
                    Behavior on color { ColorAnimation { duration: 110 } }
                    font.family: ws.theme.font; font.pixelSize: ws.theme.size; font.bold: cell.sel
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cell.modelData.activate() }
            }
        }
    }
    Rectangle {                                          // the sliding line
        id: line
        visible: ws.current !== null
        x: ws.current ? ws.current.x + 1 : 0
        width: ws.current ? ws.current.width - 2 : 0
        y: ws.height - 4 - height
        height: 2
        color: ws.theme.icon
        Behavior on x { enabled: ws.theme.motion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on width { enabled: ws.theme.motion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
}
