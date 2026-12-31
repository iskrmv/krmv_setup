// Reveal.qml - the ONE opening / closing effect of everything the shell opens (popups, panels, menus, Settings):
// it appears in the style chosen in Settings > Appearance > Animations > Popups (grow, zoom, slide, fade or none).
//   Reveal { id: rev; theme: theme; open: <should it be shown?>; cut: <is something else taking its place?> }
//   PopupWindow { visible: rev.alive; ... Rectangle { opacity: rev.v; scale: rev.scale; transformOrigin: Item.Top;
//                                             layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy } } }
//   alive  stays true until the closing effect has finished, so the window is not removed in the middle of it
//   cut    another popup / panel takes over: this one disappears AT ONCE, so two of them never lie on top of each other
//   busy   the effect is running: draw the box as ONE picture (layer.enabled), which is much lighter than redrawing every letter
//          (layer.smooth: without it the letters look jagged and tremble while the picture grows)
// Hyprland's own layer animation is off for these windows (conf/rules.lua), otherwise two effects would run on top of each other.
import QtQuick

QtObject {
    id: r
    property bool open: false
    property bool cut: false
    property var theme: null
    readonly property string style: theme && theme.popups ? theme.popups : "grow"
    readonly property real pace: theme && theme.pace ? theme.pace : 1                 // Settings > ... > Speed: 1 = normal, more = slower
    readonly property bool motion: !theme || (theme.motion && style !== "none")       // false = no animations at all
    property int showMs: 180
    property int hideMs: 110
    property real from: 0.92                             // how small it starts (style "grow")
    property real travel: 28                             // how far it slides (style "slide")
    property real v: 0                                   // 0 = hidden ... 1 = fully shown
    readonly property real start: style === "grow" ? from : (style === "zoom" ? 0.72 : 1)
    readonly property real scale: start + (1 - start) * v
    readonly property real dy: style === "slide" && busy ? -travel * (1 - v) : 0
    readonly property bool alive: open || v > 0.001
    readonly property bool busy: v > 0.001 && v < 0.999

    property NumberAnimation run: NumberAnimation { target: r; property: "v" }
    // Building the window takes a moment. The effect waits for that, otherwise its first frames would be skipped (a visible jump).
    property Timer wait: Timer { interval: 12; onTriggered: r.play() }

    function play() {
        const to = open ? 1 : 0
        run.stop()
        run.from = v; run.to = to
        run.duration = Math.max(1, Math.round((open ? showMs * (style === "zoom" || style === "slide" ? 1.25 : 1) : hideMs) * pace * Math.abs(to - v)))     // turned around half way: half the time
        run.easing.type = open && style !== "fade" ? Easing.OutQuart : Easing.OutCubic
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
