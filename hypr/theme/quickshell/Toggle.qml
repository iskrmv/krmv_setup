// Toggle.qml - on/off switch: a flat track with a square knob that slides.
import QtQuick

Rectangle {
    id: t
    required property var theme
    property bool on: false
    signal toggled()
    width: 44; height: 24
    color: on ? theme.icon : Qt.rgba(1, 1, 1, 0.10)
    border.width: on ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.16)
    Behavior on color { ColorAnimation { duration: 120 } }
    Rectangle {
        // the knob gets a little wider while you press it
        width: area.pressed ? 21 : 18; height: 18; y: 3
        x: t.on ? t.width - 3 - width : 3
        Behavior on width { NumberAnimation { duration: 90 } }
        color: t.on ? t.theme.bg : "#d0d4e8"
        Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Rectangle { anchors.fill: parent; color: "#ffffff"; opacity: area.containsMouse ? 0.07 : 0 }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: t.toggled() }
}
