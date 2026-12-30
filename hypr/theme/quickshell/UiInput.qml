// UiInput.qml - a one-line text field with a placeholder.
import QtQuick

Rectangle {
    id: f
    required property var theme
    property alias text: input.text
    property string placeholder: ""
    property int maxLength: 64
    property bool secret: false          // show dots instead of the text (passwords)
    function focusInput() { input.forceActiveFocus() }
    function selectAll() { input.selectAll() }
    property bool digits: false          // numbers only
    signal accepted()
    signal next()                        // Tab

    implicitWidth: 200
    implicitHeight: 34
    color: Qt.rgba(0, 0, 0, 0.25)
    border.width: 1
    border.color: input.activeFocus ? theme.icon : Qt.rgba(1, 1, 1, hov.hovered ? 0.24 : 0.12)
    Behavior on border.color { ColorAnimation { duration: 110 } }
    HoverHandler { id: hov; cursorShape: Qt.IBeamCursor }

    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        verticalAlignment: TextInput.AlignVCenter
        echoMode: f.secret ? TextInput.Password : TextInput.Normal
        color: f.theme.bright; clip: true; maximumLength: f.maxLength
        selectByMouse: true
        inputMethodHints: f.digits ? Qt.ImhDigitsOnly : Qt.ImhNone
        onTextEdited: if (f.digits) { const t = text.replace(/\D/g, ""); if (t !== text) text = t }
        Keys.onTabPressed: f.next()
        font.family: f.theme.font; font.pixelSize: f.theme.size - 1
        onAccepted: f.accepted()
        Text {
            visible: input.text === "" && !input.activeFocus
            anchors.fill: parent; verticalAlignment: Text.AlignVCenter
            text: f.placeholder; color: f.theme.dim
            font.family: f.theme.font; font.pixelSize: f.theme.size - 2
        }
    }
}
