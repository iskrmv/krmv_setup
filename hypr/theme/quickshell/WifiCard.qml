// WifiCard.qml - Settings > Network > Wi-Fi: ONE list, like a phone.
//   - the network you are on is first; click any other network to switch to it (one click, no "disconnect" first)
//   - a network that needs a password opens a password line right under it; a wrong password says so and lets you retry
//   - "..." on a saved network: connect by itself on/off, forget it
//   - saved networks that are not nearby are folded away at the bottom
// The work is done by scripts/wifi.sh (see SettingsApp.qml: wifiJoin / loadWifi).
import QtQuick
import QtQuick.Layouts

UiCard {
    id: card
    property bool radio: true
    property var list: []                     // wifi.sh list
    property bool scanning: false
    property string joining: ""               // the network being connected right now
    property string msg: ""                   // the last error
    property string msgSsid: ""               // ... and the network it belongs to
    property bool needPassword: false
    signal joinRequested(string ssid, string pass)
    signal powerRequested(bool on)
    signal downRequested(string uuid)
    signal forgetRequested(string uuid)
    signal autoRequested(string uuid, bool on)
    signal scanRequested()

    property string pwFor: ""                 // the network whose password line is open
    property string menuFor: ""               // the network whose "..." line is open
    property string confirmForget: ""
    property bool showFar: false
    property string qrFor: ""                 // the network whose QR code is shown

    readonly property var near: list.filter(n => n.signal >= 0)
    readonly property var far: list.filter(n => n.signal < 0 && !n.active)
    readonly property var current: { for (const n of list) if (n.active) return n; return null }

    icon: ""; title: "Wi-Fi"
    subtitle: !radio ? "Wi-Fi is switched off."
              : current ? "Connected to " + current.ssid + ""
              : "Not connected"

    onNeedPasswordChanged: if (needPassword && msgSsid !== "") { pwFor = msgSsid }

    function levelOf(s) { return s >= 75 ? 4 : s >= 50 ? 3 : s >= 25 ? 2 : 1 }
    function click(n) {
        menuFor = ""
        if (n.active || joining !== "") return
        if (n.secure && !n.saved) { pwFor = n.ssid; return }
        pwFor = ""
        joinRequested(n.ssid, "")
    }

    // ---- on / off + scan
    RowLayout {
        Layout.fillWidth: true; spacing: 10
        Toggle { theme: card.theme; on: card.radio; onToggled: card.powerRequested(!card.radio) }
        Text { text: card.radio ? "On" : "Off"; color: card.theme.bright; font.family: card.theme.font; font.pixelSize: card.theme.size }
        Item { Layout.fillWidth: true }
        UiButton { visible: card.radio; theme: card.theme; icon: ""; text: card.scanning ? "Looking..." : "Look again"
                   active: !card.scanning; onClicked: card.scanRequested() }
    }
    UiBusyBar { Layout.fillWidth: true; theme: card.theme; running: card.radio && (card.scanning || card.joining !== "") }

    Text {
        visible: card.radio && !card.scanning && card.near.length === 0
        text: "No networks found nearby."; color: card.theme.dim
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }
    Text {
        visible: card.msg !== "" && card.pwFor === ""
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: card.msg; color: card.theme.red
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }

    // ---- the networks
    Repeater {
        model: card.radio ? card.near : []
        delegate: ColumnLayout {
            id: row
            required property var modelData
            readonly property bool busy: card.joining === modelData.ssid
            Layout.fillWidth: true; spacing: 0

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 48
                color: row.modelData.active ? Qt.rgba(1, 1, 1, 0.07) : (hover.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03))
                Behavior on color { ColorAnimation { duration: 90 } }
                MouseArea {
                    id: hover
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: row.modelData.active || card.joining !== "" ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: card.click(row.modelData)
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                    spacing: 12
                    WifiIcon { level: card.levelOf(row.modelData.signal); color: row.modelData.active ? card.theme.icon : card.theme.fg; cutColor: card.theme.bg }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: row.modelData.ssid; color: card.theme.bright
                               font.family: card.theme.font; font.pixelSize: card.theme.size; font.bold: row.modelData.active }
                        Text {
                            text: row.busy ? "Connecting..."
                                  : row.modelData.active ? "Connected"
                                  : row.modelData.saved ? (row.modelData.auto ? "Saved, connects by itself" : "Saved")
                                  : row.modelData.secure ? "Needs a password" : "Open network"
                            color: row.busy || row.modelData.active ? card.theme.icon : card.theme.dim
                            font.family: card.theme.font; font.pixelSize: card.theme.size - 3
                        }
                    }
                    Text { visible: row.modelData.secure; text: ""; color: card.theme.dim
                           font.family: card.theme.font; font.pixelSize: card.theme.size - 2 }
                    UiButton { visible: row.modelData.active; theme: card.theme; kind: "ghost"; text: "Disconnect"
                               onClicked: card.downRequested(row.modelData.uuid) }
                    UiButton { visible: row.modelData.saved; theme: card.theme; kind: "ghost"; text: "⋯"
                               onClicked: card.menuFor = card.menuFor === row.modelData.ssid ? "" : row.modelData.ssid }
                }
            }
            // password line
            Rectangle {
                visible: card.pwFor === row.modelData.ssid
                Layout.fillWidth: true; implicitHeight: pwCol.implicitHeight + 20
                color: Qt.rgba(1, 1, 1, 0.05)
                onVisibleChanged: if (visible) { pwBox.text = ""; pwBox.focusInput() }
                ColumnLayout {
                    id: pwCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
                    spacing: 8
                    Text { visible: card.msg !== "" && card.msgSsid === row.modelData.ssid
                           Layout.fillWidth: true; wrapMode: Text.Wrap; text: card.msg; color: card.theme.red; font.bold: true
                           font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        UiInput { id: pwBox; theme: card.theme; secret: true; maxLength: 128; Layout.fillWidth: true
                                  placeholder: "Password for " + row.modelData.ssid
                                  onAccepted: if (text !== "") { card.joinRequested(row.modelData.ssid, text) } }
                        UiButton { theme: card.theme; kind: "primary"; text: row.busy ? "Connecting..." : "Connect"; active: card.joining === ""
                                   onClicked: if (pwBox.text !== "") card.joinRequested(row.modelData.ssid, pwBox.text) }
                        UiButton { theme: card.theme; kind: "ghost"; text: "Cancel"; onClicked: card.pwFor = "" }
                    }
                }
            }
            // the QR code of a saved network
            Rectangle {
                visible: card.qrFor === row.modelData.ssid
                Layout.fillWidth: true; implicitHeight: qrCol.implicitHeight + 28
                color: Qt.rgba(1, 1, 1, 0.05)
                onVisibleChanged: if (visible) qr.show(row.modelData.ssid); else qr.clear()
                ColumnLayout {
                    id: qrCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                    spacing: 8
                    WifiQr { id: qr; Layout.fillWidth: true; theme: card.theme }
                    UiButton { Layout.alignment: Qt.AlignHCenter; theme: card.theme; kind: "ghost"; text: "Close"; onClicked: card.qrFor = "" }
                }
            }
            // options of a saved network
            Rectangle {
                visible: card.menuFor === row.modelData.ssid && row.modelData.saved
                Layout.fillWidth: true; implicitHeight: 50
                color: Qt.rgba(1, 1, 1, 0.05)
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                    spacing: 10
                    Text { text: "Connect by itself"; color: card.theme.fg; font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                    Toggle { theme: card.theme; on: row.modelData.auto; onToggled: card.autoRequested(row.modelData.uuid, !row.modelData.auto) }
                    Item { Layout.fillWidth: true }
                    UiButton { theme: card.theme; icon: "\uf029"; text: "Share"; kind: "ghost"
                               onClicked: { card.menuFor = ""; card.qrFor = row.modelData.ssid } }
                    UiButton { theme: card.theme; text: "Change password"; kind: "ghost"
                               onClicked: { card.menuFor = ""; card.pwFor = row.modelData.ssid } }
                    UiButton { theme: card.theme; kind: card.confirmForget === row.modelData.uuid ? "danger" : "ghost"
                               text: card.confirmForget === row.modelData.uuid ? "Really forget?" : "Forget"
                               onClicked: {
                                   if (card.confirmForget === row.modelData.uuid) { card.confirmForget = ""; card.menuFor = ""; card.forgetRequested(row.modelData.uuid) }
                                   else card.confirmForget = row.modelData.uuid
                               } }
                }
            }
        }
    }

    // ---- saved, but not nearby
    Rectangle {
        visible: card.far.length > 0
        Layout.fillWidth: true; implicitHeight: 34; color: "transparent"
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (card.showFar ? "" : "") + "   Saved networks that are not nearby (" + card.far.length + ")"
            color: farArea.containsMouse ? card.theme.bright : card.theme.icon
            font.family: card.theme.font; font.pixelSize: card.theme.size - 1
        }
        MouseArea { id: farArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.showFar = !card.showFar }
    }
    Repeater {
        model: card.showFar ? card.far : []
        delegate: Rectangle {
            id: frow
            required property var modelData
            Layout.fillWidth: true; implicitHeight: 44
            color: Qt.rgba(1, 1, 1, 0.03)
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                spacing: 10
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: frow.modelData.ssid; color: card.theme.fg
                       font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                Text { text: "Connect by itself"; color: card.theme.dim; font.family: card.theme.font; font.pixelSize: card.theme.size - 3 }
                Toggle { theme: card.theme; on: frow.modelData.auto; onToggled: card.autoRequested(frow.modelData.uuid, !frow.modelData.auto) }
                UiButton { theme: card.theme; kind: card.confirmForget === frow.modelData.uuid ? "danger" : "ghost"
                           text: card.confirmForget === frow.modelData.uuid ? "Really forget?" : "Forget"
                           onClicked: {
                               if (card.confirmForget === frow.modelData.uuid) { card.confirmForget = ""; card.forgetRequested(frow.modelData.uuid) }
                               else card.confirmForget = frow.modelData.uuid
                           } }
            }
        }
    }
}
