// Chip.qml - a bar icon. Hovering it shows a floating popup (a text tip or a slider).
// A slider popup can have an "extra" area (per-app volumes, night mode) that opens smoothly with the small arrow.
import QtQuick
import Quickshell

Item {
    id: chip
    required property var theme
    property string icon: ""
    property color iconColor: theme.icon
    property string label: ""        // always-visible text (e.g. volume %)
    property string reserveLabel: "" // widest text the label can show: the chip keeps that width, so neighbours never shift
    property string tip: ""          // text shown in the floating popup on hover
    property bool ramIcon: false     // draw the RAM stick instead of a font glyph
    property int batteryLevel: -1    // 0..100 = draw the battery symbol with that charge; -1 = use the font glyph
    property bool batteryCharging: false
    property bool wifiOff: false     // Wi-Fi switched off: the symbol gets a slash
    property int wifiLevel: -1       // 0..4 = draw the Wi-Fi symbol with that many bars lit (signal strength); -1 = use the font glyph
    property bool slider: false      // popup shows a slider instead of the text tip
    property real sliderValue: 0     // 0..1
    property string sliderTitle: ""
    property Component extra: null   // optional extra content, opened with the small arrow under the slider
    property Component footer: null  // optional controls under the text of a tip (battery: power mode, keep awake)
    property real maxHeight: 640     // the most a popup may take (the bar sets it from the height of the screen)
    property bool expanded: false
    property bool lit: false         // its panel is open: keep the icon highlighted
    property bool suppress: false    // a panel is open: no hover popup on top of it
    readonly property bool hovered: area.containsMouse
    readonly property bool engaged: area.containsMouse || hoverPopup || showPopup   // icon or its popup is in use
    signal clicked()
    signal rightClicked()
    signal scrolled(int dy, bool inverted)
    signal sliderMoved(real value)

    // Only ONE popup is open at a time: hovering another icon closes this popup immediately
    property string popupId: ""
    property string activePopup: ""       // set by the bar: which icon owns the popup right now
    signal popupRequested()
    onActivePopupChanged: {
        if (popupId !== "" && activePopup !== popupId && showPopup) { showPopup = false; hoverPopup = false; closeTimer.stop() }
    }

    // The popup stays open while the mouse is over the icon OR over the popup itself
    property bool hoverPopup: false
    property bool showPopup: false
    readonly property bool wantPopup: !suppress && (tip !== "" || slider) && (area.containsMouse || hoverPopup)
    onWantPopupChanged: { if (wantPopup) { popupRequested(); showPopup = true; closeTimer.stop() } else closeTimer.restart() }
    // While the popup grows or shrinks the window is re-positioned and the pointer can briefly "leave" it:
    // keep it open for a moment so that never closes it by accident.
    property bool holdOpen: false
    Timer { id: holdTimer; interval: 900; onTriggered: { chip.holdOpen = false; if (!chip.wantPopup) closeTimer.restart() } }
    Timer { id: closeTimer; interval: 250; onTriggered: { if (!chip.holdOpen) chip.showPopup = false } }

    // ---- popup geometry: the box is an accordion (SmoothSize.qml), the window does not follow it step by step ----
    readonly property real baseH: sliderCol.implicitHeight + 28
    readonly property real footH: footer !== null && footLoader.item ? footLoader.item.implicitHeight + 14 : 0
    readonly property real extraH: (expanded && extraLoader.item) ? extraLoader.item.implicitHeight + 10 : 0
    readonly property real targetH: Math.ceil(slider ? baseH + extraH : tipText.implicitHeight + 28 + footH)      // whole pixels: half a pixel cut the bottom border off
    SmoothSize { id: boxSize; target: chip.targetH; shown: rev.alive; motion: chip.theme.motion; ms: 220 }
    // The text of a tip changes while you look at it (CPU, network speed). The popup may get wider, but it does not get narrower
    // before it is closed: otherwise it would twitch from side to side twice a second.
    property real tipW: 0
    readonly property real tipNeeds: Math.ceil(Math.max(tipText.implicitWidth, footer !== null && footLoader.item ? footLoader.item.implicitWidth : 0)) + 28
    onTipNeedsChanged: tipW = rev.alive ? Math.max(tipW, tipNeeds) : tipNeeds

    // the extra content stays loaded while it folds away
    property bool showExtra: false
    Timer { id: unloadTimer; interval: 280; onTriggered: chip.showExtra = false }
    onExpandedChanged: {
        holdOpen = true; holdTimer.restart(); closeTimer.stop()
        if (expanded) { unloadTimer.stop(); showExtra = true } else unloadTimer.restart()
    }
    onShowPopupChanged: {
        if (!showPopup) { holdOpen = false; holdTimer.stop(); hoverPopup = false }
    }

    implicitWidth: row.implicitWidth
    implicitHeight: 30

    Rectangle {                                           // a soft tile behind the icon you point at (or whose panel is open)
        anchors { fill: parent; leftMargin: -6; rightMargin: -6; topMargin: 3; bottomMargin: 3 }
        color: Qt.rgba(1, 1, 1, area.pressed ? 0.14 : (chip.lit || chip.engaged ? 0.08 : 0))
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    Row {
        id: row
        spacing: 6
        anchors.verticalCenter: parent.verticalCenter
        RamIcon { visible: chip.ramIcon; color: chip.iconColor }
        Item {                                            // the battery symbol (low: amber, very low: red; a bolt while charging)
            visible: chip.batteryLevel >= 0
            width: 24; height: chip.theme.size + 6
            BatteryIcon {
                anchors.centerIn: parent; width: 22; height: 12
                level: chip.batteryLevel; charging: chip.batteryCharging
                color: chip.iconColor; red: chip.theme.red; boltColor: chip.theme.bg
            }
        }
        Item {                                            // same height as the text icons, so the Wi-Fi symbol sits on the same line
            visible: chip.wifiLevel >= 0
            width: wifiSym.implicitWidth; height: chip.theme.size + 6
            WifiIcon { id: wifiSym; anchors.centerIn: parent; level: chip.wifiLevel; off: chip.wifiOff; color: chip.iconColor; cutColor: chip.theme.bg }
        }
        Text { visible: !chip.ramIcon && chip.wifiLevel < 0 && chip.batteryLevel < 0; text: chip.icon; color: chip.iconColor; font.family: chip.theme.font; font.pixelSize: chip.theme.size + 2 }
        TextMetrics { id: reserveMetrics; text: chip.reserveLabel; font.family: chip.theme.font; font.pixelSize: chip.theme.size }
        Text {
            visible: chip.label !== ""; text: chip.label; color: chip.theme.fg
            width: chip.reserveLabel !== "" ? Math.ceil(reserveMetrics.advanceWidth) + 1 : implicitWidth
            horizontalAlignment: Text.AlignLeft
            font.family: chip.theme.font; font.pixelSize: chip.theme.size
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { if (mouse.button === Qt.RightButton) chip.rightClicked(); else chip.clicked() }
        onWheel: wheel => chip.scrolled(wheel.angleDelta.y, wheel.inverted)
    }

    // the popup starts small and grows, and shrinks when it closes; when another icon opens its popup this one is gone at once
    Reveal {
        id: rev
        theme: chip.theme; open: chip.showPopup
        cut: chip.activePopup !== "" && chip.activePopup !== chip.popupId
        onAliveChanged: if (!alive) { chip.expanded = false; chip.showExtra = false; unloadTimer.stop(); chip.tipW = chip.tipNeeds }
    }
    PopupWindow {
        visible: rev.alive
        anchor.item: chip
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        implicitWidth: chip.slider ? 300 : chip.tipW
        // With an extra area the window is as tall as it may ever get and never changes its size; only the box inside it grows.
        // (A popup that is resized a few times in a row can freeze.) Clicks next to the box go through to what is below.
        implicitHeight: chip.extra !== null ? chip.maxHeight : boxSize.window + 6
        mask: Region { item: box }
        color: "transparent"

        Rectangle {
            id: box
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 6 }
            height: chip.extra !== null ? Math.min(boxSize.size, chip.maxHeight - 6) : boxSize.size
            opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
            clip: true
            color: chip.theme.surface
            border.color: chip.theme.muted
            border.width: 1

            HoverHandler { onHoveredChanged: chip.hoverPopup = hovered }

            Text {
                id: tipText
                visible: !chip.slider
                x: 14; y: 14
                text: chip.tip
                color: chip.theme.fg
                font.family: chip.theme.font
                font.pixelSize: chip.theme.size - 1
                lineHeight: 1.25
            }

            Loader {
                id: footLoader
                anchors { left: parent.left; right: parent.right; top: tipText.bottom; leftMargin: 14; rightMargin: 14; topMargin: 14 }
                active: !chip.slider && chip.footer !== null
                sourceComponent: chip.footer
            }

            // the slider part (always the same)
            Column {
                id: sliderCol
                visible: chip.slider
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10
                Item {
                    width: parent.width
                    height: titleText.implicitHeight
                    Text {
                        id: titleText
                        text: chip.sliderTitle
                        color: chip.theme.fg
                        font.family: chip.theme.font
                        font.pixelSize: chip.theme.size - 1
                    }
                    // Small arrow (right, next to the title): opens / closes the extra area. It turns smoothly.
                    Text {
                        id: arrow
                        visible: chip.extra !== null
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: "\uf078"
                        rotation: chip.expanded ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        color: arrowArea.containsMouse ? chip.theme.icon : chip.theme.dim
                        font.family: chip.theme.font
                        font.pixelSize: chip.theme.size - 2
                    }
                    MouseArea {
                        id: arrowArea
                        visible: chip.extra !== null
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: -14 }
                        width: 56; height: parent.height + 20
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: chip.expanded = !chip.expanded
                    }
                }
                Slider {
                    width: parent.width
                    theme: chip.theme
                    value: chip.sliderValue
                    onMoved: v => chip.sliderMoved(v)
                    onWheeled: (dy, inv) => chip.scrolled(dy, inv)
                }
            }

            // the extra content sits under the slider part and is revealed by the growing box
            Loader {
                id: extraLoader
                anchors { left: parent.left; right: parent.right; top: sliderCol.bottom; leftMargin: 14; rightMargin: 14; topMargin: 10 }
                active: chip.showExtra && chip.extra !== null
                sourceComponent: chip.extra
                opacity: chip.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }
    }
}
