// NotificationCard.qml - one notification with a countdown bar at the bottom
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications

Rectangle {
    id: card
    required property var theme
    required property var notif          // Notification
    property int duration: 10000
    property real remaining: 1.0          // 1 -> 0 over `duration` ms
    readonly property bool critical: notif.urgency === NotificationUrgency.Critical

    signal leaving(var action)            // Notifications.qml slides the card out, then calls action()
    implicitHeight: content.implicitHeight + 27
    color: theme.surface
    border.width: 1
    border.color: critical ? theme.red : theme.muted

    function iconSource() {
        if (notif.image !== "") return notif.image
        const a = notif.appIcon
        if (a === "") return ""
        if (a.startsWith("/")) return "file://" + a
        // check = true: an icon the theme does not have gives "" instead of the pink/black "missing" checkerboard
        return Quickshell.iconPath(a, true)
    }
    // The low-battery warning gets a drawn battery (BatteryIcon) with the charge in it, not a theme icon that may be missing.
    // (also a warning from another program: "Battery ..." with a percentage in the text)
    readonly property bool isBattery: (notif.appIcon || "").toLowerCase().indexOf("battery") >= 0
                                      || ((notif.summary || "").toLowerCase().indexOf("battery") >= 0 && /\d+\s*%/.test(notif.body || ""))
    readonly property real batteryLevel: {
        const m = /(\d+)\s*%/.exec((notif.summary || "") + " " + (notif.body || ""))
        if (m) return parseInt(m[1])
        const a = (notif.appIcon || "").toLowerCase()
        return a.indexOf("empty") >= 0 ? 5 : (a.indexOf("low") >= 0 ? 10 : (a.indexOf("caution") >= 0 ? 20 : 50))
    }
    // a glyph that stands in when there is no usable icon (theme colored)
    function fallbackGlyph() {
        const a = (notif.appIcon || "").toLowerCase()
        if (a.indexOf("battery") >= 0) return (a.indexOf("empty") >= 0 || a.indexOf("low") >= 0) ? "\uf244" : "\uf243"
        if (a.indexOf("network") >= 0 || a.indexOf("wifi") >= 0) return "\uf1eb"
        if (a.indexOf("mail") >= 0 || a.indexOf("message") >= 0) return "\uf0e0"
        if (a.indexOf("volume") >= 0 || a.indexOf("audio") >= 0) return "\uf028"
        if (a.indexOf("appointment") >= 0 || a.indexOf("alarm") >= 0 || a.indexOf("clock") >= 0) return "\uf017"
        return critical ? "\uf071" : "\uf0f3"
    }
    function hasExtraActions() {
        for (let i = 0; i < notif.actions.length; i++)
            if (notif.actions[i].identifier !== "default") return true
        return false
    }
    // Click: jump to the app's window (switches to its workspace), then run the default action
    // (e.g. open that chat). Without a default action the notification is just closed.
    function activate() {
        if (["", "notify-send", "Battery"].indexOf(notif.appName) < 0) Quickshell.execDetached(["sh", "-c", "sh \"$HOME/.config/hypr/scripts/focus-app.sh\" \"$1\" \"$2\"",
                                 "_", notif.appName, notif.desktopEntry || ""])
        for (let i = 0; i < notif.actions.length; i++)
            if (notif.actions[i].identifier === "default") { const act = notif.actions[i]; leaving(() => act.invoke()); return }
        leaving(() => card.notif.dismiss())
    }
    function sendReply() {
        if (replyInput.text.trim() === "") return
        notif.sendInlineReply(replyInput.text)
        replyInput.text = ""
        card.wantsTyping(false)
    }
    // Keyboard focus is requested only while you type a reply; a new notification never steals it.
    signal wantsTyping(bool on)
    Timer { id: focusTimer; interval: 80; onTriggered: replyInput.forceActiveFocus() }

    // The countdown. It pauses while the mouse is over the card.
    // duration 0 = stays until you close it (Settings > Notifications)
    // 20 small steps a second: less than two pixels each, so it looks smooth, for a third of the drawing work of a 60 fps animation.
    Timer {
        interval: 50; repeat: true
        running: card.duration > 0 && card.remaining > 0 && !hover.hovered && !replyInput.activeFocus      // no countdown while you read or type
        onTriggered: {
            card.remaining = Math.max(0, card.remaining - interval / Math.max(1, card.duration))
            if (card.remaining === 0) card.leaving(() => card.notif.expire())
        }
    }
    HoverHandler { id: hover }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { if (mouse.button === Qt.RightButton) card.leaving(() => card.notif.dismiss()); else card.activate() }
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Item {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                IconImage {
                    id: cardIcon
                    anchors.fill: parent
                    visible: !card.isBattery && card.iconSource() !== "" && status === Image.Ready
                    source: card.iconSource()
                    implicitSize: 40
                }
                // the low-battery warning: a tile with a drawn battery
                Rectangle {
                    anchors.fill: parent
                    visible: card.isBattery
                    color: card.batteryLevel <= 10 ? Qt.rgba(0.97, 0.46, 0.56, 0.14) : (card.batteryLevel <= 20 ? Qt.rgba(0.88, 0.69, 0.41, 0.14) : Qt.rgba(0.05, 0.73, 0.84, 0.13))
                    border.width: 1; border.color: bat.tint
                    BatteryIcon {
                        id: bat
                        anchors.centerIn: parent
                        width: 26; height: 14
                        level: card.batteryLevel
                        color: card.theme.icon; red: card.theme.red
                    }
                }
                // no icon, or one that could not be loaded: a tile in the theme colors
                Rectangle {
                    anchors.fill: parent
                    visible: !cardIcon.visible && !card.isBattery
                    color: card.critical ? Qt.rgba(0.97, 0.46, 0.56, 0.14) : Qt.rgba(0.05, 0.73, 0.84, 0.13)
                    border.width: 1; border.color: card.critical ? card.theme.red : card.theme.icon
                    Text {
                        anchors.centerIn: parent
                        text: card.fallbackGlyph()
                        color: card.critical ? card.theme.red : card.theme.icon
                        font.family: card.theme.font; font.pixelSize: 20
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {                                          // which app it comes from, small, above the title
                    visible: text !== ""
                    Layout.fillWidth: true
                    text: card.notif.appName === "notify-send" ? "" : card.notif.appName
                    color: card.critical ? card.theme.red : card.theme.icon
                    elide: Text.ElideRight
                    font.family: card.theme.font; font.pixelSize: card.theme.size - 4
                }
                Text {
                    Layout.fillWidth: true
                    text: card.notif.summary
                    color: card.theme.bright; font.bold: true
                    font.family: card.theme.font; font.pixelSize: card.theme.size - 1
                    elide: Text.ElideRight
                }
                Text {
                    visible: card.notif.body !== ""
                    Layout.fillWidth: true
                    text: card.notif.body
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: card.theme.fg
                    font.family: card.theme.font; font.pixelSize: card.theme.size - 2
                }
            }
        }

        RowLayout {
            visible: card.hasExtraActions()
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: card.notif.actions
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    visible: modelData.identifier !== "default"
                    implicitWidth: label.implicitWidth + 20
                    implicitHeight: 26
                    color: btnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                    border.width: 1
                    border.color: card.theme.muted
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: btn.modelData.text
                        color: card.theme.icon
                        font.family: card.theme.font; font.pixelSize: card.theme.size - 3
                    }
                    MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; onClicked: btn.modelData.invoke() }
                }
            }
        }

        // Inline reply (Telegram, Discord, ...): shown when the app supports replying from the notification
        Rectangle {
            visible: card.notif.hasInlineReply === true
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            color: Qt.rgba(1, 1, 1, 0.06)
            border.width: 1
            border.color: replyInput.activeFocus ? card.theme.icon : card.theme.muted
            MouseArea { anchors.fill: parent; onPressed: mouse => { card.wantsTyping(true); focusTimer.restart(); mouse.accepted = false } }
            TextInput {
                id: replyInput
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter
                color: card.theme.fg; clip: true
                font.family: card.theme.font; font.pixelSize: card.theme.size - 2
                onAccepted: card.sendReply()
                Keys.onEscapePressed: { replyInput.focus = false; card.wantsTyping(false) }
                Text {
                    visible: replyInput.text === ""
                    anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                    text: (card.notif.inlineReplyPlaceholder || "Reply") + "  (Enter to send)"
                    color: card.theme.dim; elide: Text.ElideRight
                    font.family: card.theme.font; font.pixelSize: card.theme.size - 2
                }
            }
        }
    }

    // Countdown bar (full width = just arrived, empty = about to disappear)
    Rectangle {
        anchors { left: parent.left; bottom: parent.bottom }
        height: 3
        visible: card.duration > 0
        width: Math.round(parent.width * card.remaining)
        color: card.critical ? card.theme.red : card.theme.icon
    }
}
