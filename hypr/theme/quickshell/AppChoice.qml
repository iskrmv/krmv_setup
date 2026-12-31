// AppChoice.qml - the button that shows the app now in use; a click opens the list to choose another one.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: b
    required property var theme
    property string name: ""
    property string icon: ""
    signal clicked()
    implicitWidth: 230; implicitHeight: 34
    color: area.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)
    border.width: 1; border.color: area.containsMouse ? theme.icon : Qt.rgba(1, 1, 1, 0.12)
    RowLayout {
        anchors { fill: parent; leftMargin: 9; rightMargin: 10 }
        spacing: 9
        AppIcon { visible: b.name !== ""; theme: b.theme; icon: b.icon; size: 18 }
        Text {
            Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText
            text: b.name !== "" ? b.name : "Choose an app"; color: b.name !== "" ? b.theme.fg : b.theme.dim
            font.family: b.theme.font; font.pixelSize: b.theme.size - 1
        }
        Text { text: "\uf078"; color: b.theme.dim; font.family: b.theme.font; font.pixelSize: 9 }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
