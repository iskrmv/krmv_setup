// Notifications.qml - notification daemon + popups.
// Settings > Notifications (scripts/notify.sh, read again on "qs ipc call notify reload"): do not disturb, how long a popup
// stays (with a countdown bar; 0 = until closed), the corner, a short sound, and apps whose notifications are hidden.
// Do not disturb still shows urgent ones (low battery, for example).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland

Scope {
    id: root
    required property var theme
    property var conf: ({ dnd: false, seconds: 10, position: "top-right", sound: false, muted: [], apps: [] })
    readonly property int timeout: conf.seconds * 1000                     // ms; 0 = until you close it
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/notify.sh"
    property var seenQueue: []

    function reload() { confProc.running = true }
    Component.onCompleted: reload()
    Process {
        id: confProc
        command: ["sh", root.script, "get"]
        stdout: StdioCollector { onStreamFinished: { try { root.conf = JSON.parse(text) } catch (e) {} } }
    }
    // remember the apps that send notifications, so Settings can list them (one small call per new app)
    function remember(app) {
        if (app === "" || root.conf.apps.indexOf(app) >= 0 || root.seenQueue.indexOf(app) >= 0) return
        root.seenQueue = root.seenQueue.concat([app])
        const c = Object.assign({}, root.conf); c.apps = c.apps.concat([app]); root.conf = c
        if (!seenProc.running) nextSeen()
    }
    function nextSeen() {
        if (root.seenQueue.length === 0) return
        seenProc.command = ["sh", root.script, "seen", root.seenQueue[0]]
        root.seenQueue = root.seenQueue.slice(1)
        seenProc.running = true
    }
    Process { id: seenProc; onExited: root.nextSeen() }
    Process { id: soundProc; command: ["sh", "-c", "paplay /usr/share/sounds/freedesktop/stereo/message.oga 2>/dev/null || pw-play /usr/share/sounds/freedesktop/stereo/message.oga"] }
    IpcHandler {
        target: "notify"
        function reload(): void { root.reload() }
    }

    NotificationServer {
        id: server
        actionsSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        onNotification: notification => {
            const app = notification.appName || ""
            root.remember(app)
            const urgent = notification.urgency === NotificationUrgency.Critical
            if (root.conf.muted.indexOf(app) >= 0 && !urgent) return          // hidden app: not shown at all
            if ((root.conf.dnd || root.quiet) && !urgent) return                              // do not disturb
            if (app === "Battery") root.dropFrom(app)                          // the new warning takes the place of the old one
            notification.tracked = true
            if (root.conf.sound && !soundProc.running) soundProc.running = true
        }
        // Newer Quickshell versions can show a reply box for chat apps. Older ones ignore this line.
        Component.onCompleted: { try { server.inlineReplySupported = true } catch (e) {} }
    }

    function dropFrom(app) { for (const n of [...server.trackedNotifications.values]) if (n.appName === app) n.dismiss() }
    // the reason is gone (the charger is plugged in): these cards leave by themselves
    function closeFrom(app) {
        for (let i = 0; i < cards.count; i++) {
            const c = cards.itemAt(i)
            if (c && c.modelData.appName === app) { const n = c.modelData; c.leave(() => n.dismiss()) }
        }
    }

    // shell.qml: room to leave at the right edge (the Wi-Fi / Bluetooth panel opens in the same corner)
    property real sideShift: 0
    property bool quiet: false            // game mode

    // The window has room to spare and lets clicks through everywhere except on the cards. It is only resized in big steps (and
    // shrinks a moment after a card has left), never while a card is moving: that made the cards jump.
    PanelWindow {
        id: popup
        property bool typing: false            // true only while you type into a reply box
        screen: Quickshell.screens[0]
        visible: server.trackedNotifications.values.length > 0
        onVisibleChanged: if (!visible) typing = false
        readonly property bool atTop: root.conf.position.indexOf("top") === 0
        readonly property bool atRight: root.conf.position.indexOf("right") > 0
        anchors { top: atTop; bottom: !atTop; right: atRight; left: !atRight }
        margins { top: 38; bottom: 12; right: 12 + (atTop && atRight ? root.sideShift : 0); left: 12 }
        exclusionMode: ExclusionMode.Ignore
        // Never take the keyboard from the app you are working in; ask for it only while a reply is typed.
        WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "krmv-ui"
        implicitWidth: 360
        implicitHeight: room
        property real room: 260
        readonly property real roomMax: Math.max(260, (screen ? screen.height : 800) - 60)
        function need() {
            let h = 0
            for (let i = 0; i < cards.count; i++) { const c = cards.itemAt(i); if (c) h += c.fullHeight }
            return Math.min(roomMax, Math.ceil((h + 1) / 260) * 260)
        }
        function measure() { const n = need(); if (n > room) room = n; else shrinkTimer.restart() }
        Timer { id: shrinkTimer; interval: 500; onTriggered: popup.room = popup.need() }
        color: "transparent"
        mask: Region { item: list }

        Column {
            id: list
            width: parent.width
            y: popup.atTop ? 0 : parent.height - height

            Repeater {
                id: cards
                model: server.trackedNotifications
                onCountChanged: popup.measure()
                // The place of one card. It opens and closes smoothly, so the other cards glide up or down instead of jumping.
                delegate: Item {
                    id: slot
                    required property var modelData
                    property real v: 0                    // 0 = gone ... 1 = there
                    property var after: null              // what to do once the card has left
                    readonly property real fullHeight: card.implicitHeight + 8
                    onFullHeightChanged: popup.measure()
                    width: list.width
                    height: Math.round((card.implicitHeight + 8) * Math.min(1, v * 1.6))     // the space opens first ...
                    clip: moveAnim.running
                    function leave(action) {
                        if (after !== null) return
                        after = action
                        popup.typing = false
                        moveAnim.to = 0; moveAnim.duration = root.theme.motion ? 150 * root.theme.pace : 1
                        moveAnim.restart()
                    }
                    Component.onCompleted: { moveAnim.to = 1; moveAnim.duration = root.theme.motion ? 240 * root.theme.pace : 1; moveAnim.start() }
                    NumberAnimation {
                        id: moveAnim
                        target: slot; property: "v"; easing.type: Easing.OutCubic
                        onFinished: if (slot.after !== null) slot.after()
                    }
                    NotificationCard {
                        id: card
                        width: parent.width; height: implicitHeight
                        x: Math.round((1 - slot.v) * (popup.atRight ? 48 : -48))                    // ... and the card slides into it
                        opacity: slot.v
                        layer.enabled: moveAnim.running; layer.smooth: true
                        theme: root.theme
                        notif: slot.modelData
                        onWantsTyping: on => popup.typing = on
                        onLeaving: action => slot.leave(action)
                        // an urgent one that asks to stay (timeout 0) stays until it is closed
                        duration: critical && slot.modelData.expireTimeout === 0 ? 0 : root.timeout
                    }
                }
            }
        }
    }
}
