// Reveal.qml - the opening / closing effect of the bar's popups: they start small and grow to full size while they fade in,
// and shrink and fade out when they close (like the Wi-Fi and Bluetooth panels).
// Use it like this:
//   Reveal { id: rev; open: <when the popup should be shown> }
//   PopupWindow { visible: rev.alive; ... Rectangle { opacity: rev.v; scale: 0.9 + 0.1 * rev.v; transformOrigin: Item.Top ... } }
// `alive` stays true until the closing effect has finished, so the window is not removed in the middle of it.
import QtQuick

QtObject {
    id: r
    property bool open: false
    property real v: 0                                   // 0 = hidden ... 1 = fully shown
    readonly property bool alive: open || v > 0.001
    Behavior on v { NumberAnimation { duration: r.open ? 160 : 110; easing.type: Easing.OutCubic } }
    onOpenChanged: v = open ? 1 : 0
}
