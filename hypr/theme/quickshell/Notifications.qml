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
            if (root.conf.dnd && !urgent) return                              // do not disturb
            notification.tracked = true
            if (root.conf.sound && !soundProc.running) soundProc.running = true
        }
        // Newer Quickshell versions can show a reply box for chat apps. Older ones ignore this line.
        Component.onCompleted: { try { server.inlineReplySupported = true } catch (e) {} }
    }

    PanelWindow {
        id: popup
        property bool typing: false            // true only while you type into a reply box
        screen: Quickshell.screens[0]
        visible: server.trackedNotifications.values.length > 0
        onVisibleChanged: if (!visible) typing = false
        readonly property bool atTop: root.conf.position.indexOf("top") === 0
        readonly property bool atRight: root.conf.position.indexOf("right") > 0
        anchors { top: atTop; bottom: !atTop; right: atRight; left: !atRight }
        margins { top: 38; bottom: 12; right: 12; left: 12 }
        exclusionMode: ExclusionMode.Ignore
        // Never take the keyboard from the app you are working in; ask for it only while a reply is typed.
        WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        implicitWidth: 360
        implicitHeight: list.implicitHeight
        color: "transparent"

        ColumnLayout {
            id: list
            width: parent.width
            spacing: 8

            Repeater {
                model: server.trackedNotifications
                delegate: NotificationCard {
                    required property var modelData
                    theme: root.theme
                    notif: modelData
                    onWantsTyping: on => popup.typing = on
                    duration: root.timeout
                }
            }
        }
    }
}
