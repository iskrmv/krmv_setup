// TrayMenu.qml - tray icon right-click menu (drawn by us, matches the theme)
import QtQuick
import QtQuick.Layouts
import Quickshell

PopupWindow {
    id: pop
    required property var theme
    required property var sni        // SystemTrayItem
    required property Item target    // the icon the menu opens under
    property var currentMenu: null
    property string popupId: ""
    property string activePopup: ""
    signal popupRequested()
    onActivePopupChanged: if ((rev.open || loadTimer.running) && activePopup !== popupId) closeMenu()      // another popup opened: this menu makes room

    anchor.item: target
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    implicitWidth: 230
    // The window is as tall as it may ever get and never changes its size; only the box inside it grows. (A popup that was resized a few
    // times in a row froze: the old picture stayed on the screen, stretched.) Clicks next to the box go through to what is below.
    property real maxHeight: 640
    implicitHeight: maxHeight
    mask: Region { item: menuBox }
    color: "transparent"

    Reveal {
        id: rev
        theme: pop.theme; cut: pop.activePopup !== "" && pop.activePopup !== pop.popupId
        onAliveChanged: if (!alive && !loadTimer.running) pop.currentMenu = null
    }
    SmoothSize { id: boxSize; target: Math.ceil(col.implicitHeight) + 16; shown: rev.alive; motion: pop.theme.motion }     // submenus slide open
    visible: rev.alive
    readonly property bool isOpen: rev.open

    function openMenu() {
        currentMenu = sni.menu
        popupRequested()
        waited = 0
        loadTimer.restart()
    }
    // The program sends its menu a moment after the first question. The window opens when the entries are there (after 0.3 s at the
    // latest): opened empty and resized at once, it stayed invisible, so the first right click seemed to do nothing.
    property int waited: 0
    Timer {
        id: loadTimer
        interval: 20
        onTriggered: {
            pop.waited += interval
            if (opener.children.values.length === 0 && pop.waited < 300) { restart(); return }
            rev.open = true
            closeTimer.interval = 3500   // closes itself if the mouse never enters the menu
            closeTimer.restart()
        }
    }
    function closeMenu() { rev.open = false; loadTimer.stop(); closeTimer.stop() }

    Timer { id: closeTimer; onTriggered: pop.closeMenu() }
    QsMenuOpener { id: opener; menu: pop.currentMenu }
    // Holds on to the main menu while you are in a submenu. Without it the program's menu was thrown away on the way: every submenu was empty.
    QsMenuOpener { menu: pop.currentMenu !== null ? pop.sni.menu : null }

    Rectangle {
        id: menuBox
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 11 }          // (the same line as the other popups)
        height: Math.min(boxSize.size, pop.maxHeight - 11)
        clip: true
        color: pop.theme.surface
        border.color: pop.theme.muted
        border.width: 1
        opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) closeTimer.stop()
                else { closeTimer.interval = 600; closeTimer.restart() }
            }
        }

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 2

            // Back out of a submenu
            Rectangle {
                visible: pop.currentMenu !== pop.sni.menu
                Layout.fillWidth: true; height: 28; radius: 0
                color: backMa.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                Text {
                    anchors.verticalCenter: parent.verticalCenter; x: 10
                    text: "\uf053  Back"; color: pop.theme.icon
                    font.family: pop.theme.font; font.pixelSize: pop.theme.size - 1
                }
                MouseArea { id: backMa; anchors.fill: parent; hoverEnabled: true; onClicked: pop.currentMenu = pop.sni.menu }
            }

            Text {
                visible: opener.children.values.length === 0
                text: "Menu is empty"
                color: pop.theme.muted; leftPadding: 10; topPadding: 4; bottomPadding: 4
                font.family: pop.theme.font; font.pixelSize: pop.theme.size - 1
            }

            Repeater {
                model: opener.children
                delegate: Item {
                    id: entry
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: modelData.isSeparator ? 9 : 30

                    Rectangle {
                        visible: entry.modelData.isSeparator
                        anchors.centerIn: parent
                        width: parent.width - 8; height: 1
                        color: pop.theme.muted
                    }
                    Rectangle {
                        visible: !entry.modelData.isSeparator
                        anchors.fill: parent; radius: 0
                        color: ma.containsMouse && entry.modelData.enabled ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            Text {
                                Layout.fillWidth: true
                                text: entry.modelData.text
                                elide: Text.ElideRight
                                color: entry.modelData.enabled ? pop.theme.fg : pop.theme.muted
                                font.family: pop.theme.font; font.pixelSize: pop.theme.size - 1
                            }
                            Text {
                                visible: entry.modelData.hasChildren
                                text: "\uf054"; color: pop.theme.muted
                                font.family: pop.theme.font; font.pixelSize: pop.theme.size - 3
                            }
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent; hoverEnabled: true
                            enabled: entry.modelData.enabled
                            onClicked: {
                                if (entry.modelData.hasChildren) pop.currentMenu = entry.modelData
                                else { entry.modelData.triggered(); pop.closeMenu() }
                            }
                        }
                    }
                }
            }
        }
    }
}
