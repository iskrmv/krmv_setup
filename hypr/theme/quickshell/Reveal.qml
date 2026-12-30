// Reveal.qml - the ONE opening / closing effect of everything the shell opens (popups, panels, menus, Settings):
// it starts small and grows to full size while it fades in, and shrinks and fades out when it closes.
//   Reveal { id: rev; motion: theme.motion; open: <should it be shown?>; cut: <is something else taking its place?> }
//   PopupWindow { visible: rev.alive; ... Rectangle { opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top; layer.enabled: rev.busy } }
//   alive  stays true until the closing effect has finished, so the window is not removed in the middle of it
//   cut    another popup / panel takes over: this one disappears AT ONCE, so two of them never lie on top of each other
//   busy   the effect is running: draw the box as ONE picture (layer.enabled), which is much lighter than redrawing every letter
// Hyprland's own layer animation is off for these windows (conf/rules.lua), otherwise two effects would run on top of each other.
import QtQuick

QtObject {
    id: r
    property bool open: false
    property bool cut: false
    property bool motion: true                           // false = no animations (Settings > System > Animations > Off)
    property int showMs: 180
    property int hideMs: 110
    property real from: 0.92                             // how small it starts
    property real v: 0                                   // 0 = hidden ... 1 = fully shown
    readonly property real scale: from + (1 - from) * v
    readonly property bool alive: open || v > 0.001
    readonly property bool busy: v > 0.001 && v < 0.999

    property NumberAnimation run: NumberAnimation { target: r; property: "v" }
    // Building the window takes a moment. The effect waits for that, otherwise its first frames would be skipped (a visible jump).
    property Timer wait: Timer { interval: 12; onTriggered: r.play() }

    function play() {
        const to = open ? 1 : 0
        run.stop()
        run.from = v; run.to = to
        run.duration = Math.max(1, Math.round((open ? showMs : hideMs) * Math.abs(to - v)))     // turned around half way: half the time
        run.easing.type = Easing.OutCubic
        run.start()
    }
    function go() {
        wait.stop()
        if (!motion || (cut && !open)) { run.stop(); v = open ? 1 : 0 }
        else if (open && v === 0) wait.start()
        else play()
    }
    onOpenChanged: go()
    onCutChanged: if (cut && !open) go()
    Component.onCompleted: if (open && v === 0 && !wait.running) go()
}
