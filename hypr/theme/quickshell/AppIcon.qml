// AppIcon.qml - the picture of an app, from the icon theme or a file; a plain symbol when it has none.
import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: pic
    required property var theme
    property string icon: ""
    property int size: 20
    readonly property string source: icon === "" ? "" : (icon[0] === "/" ? "file://" + icon : Quickshell.iconPath(icon, true))
    width: size; height: size
    implicitWidth: size; implicitHeight: size
    IconImage { anchors.fill: parent; visible: pic.source !== ""; source: pic.source; asynchronous: true }
    Text { anchors.centerIn: parent; visible: pic.source === ""; text: "\uf2d0"; color: pic.theme.dim; font.family: pic.theme.font; font.pixelSize: pic.size - 4 }
}
