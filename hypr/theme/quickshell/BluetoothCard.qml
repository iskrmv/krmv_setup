// BluetoothCard.qml - Settings > Devices > Bluetooth (scripts/bt.sh): on/off, this computer's name, visible to others,
// your devices (connect, disconnect, battery, rename, connect by itself, block, forget) and finding new ones to pair.
import QtQuick
import QtQuick.Layouts

UiCard {
    id: card
    property var bt: ({ present: false, powered: false, discoverable: false, name: "", devices: [] })
    property string busy: ""                  // "scan" or the address of a device that is pairing / connecting
    property string msg: ""
    signal actRequested(var args)             // quick: power, trust, rename ...
    signal slowRequested(var args, string key) // slow: scan, pair, connect (they get their own process)

    property string openMac: ""
    property string confirmForget: ""
    property bool renamingSelf: false
    readonly property var mine: bt.devices.filter(d => d.paired)
    readonly property var found: bt.devices.filter(d => !d.paired)

    icon: ""; title: "Bluetooth"
    subtitle: !bt.present ? "No Bluetooth adapter found."
              : !bt.powered ? "Bluetooth is off."
              : "Headphones, mice, keyboards, phones. Click a device to connect or disconnect it."

    function kindIcon(k) {
        if (k.indexOf("audio") === 0 || k.indexOf("headset") >= 0 || k.indexOf("headphone") >= 0) return ""
        if (k.indexOf("mouse") >= 0) return ""
        if (k.indexOf("keyboard") >= 0) return ""
        if (k.indexOf("phone") >= 0) return ""
        if (k.indexOf("gaming") >= 0 || k.indexOf("joystick") >= 0) return ""
        return ""
    }

    // ---- on / off, name, visible
    RowLayout {
        visible: card.bt.present
        Layout.fillWidth: true; spacing: 10
        Toggle { theme: card.theme; on: card.bt.powered; onToggled: card.actRequested(["bt", "power", card.bt.powered ? "off" : "on"]) }
        Text { text: card.bt.powered ? "On" : "Off"; color: card.theme.bright; font.family: card.theme.font; font.pixelSize: card.theme.size }
        Item { Layout.fillWidth: true }
        UiButton { visible: card.bt.powered; theme: card.theme; icon: ""; text: card.busy === "scan" ? "Looking..." : "Find new devices"
                   active: card.busy === ""; onClicked: card.slowRequested(["bt", "scan"], "scan") }
    }
    UiBusyBar { Layout.fillWidth: true; theme: card.theme; running: card.busy !== "" }
    Text {
        visible: card.msg !== ""
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: card.msg; color: card.theme.icon
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }
    UiRow {
        visible: card.bt.present && card.bt.powered
        theme: card.theme; title: "This computer's name"
        subtitle: card.renamingSelf ? "Type a new name and press Enter." : card.bt.name
        UiInput { id: selfName; visible: card.renamingSelf; theme: card.theme; implicitWidth: 220; maxLength: 40
                  onAccepted: if (text.trim() !== "") { card.actRequested(["bt", "name", text.trim()]); card.renamingSelf = false } }
        UiButton { theme: card.theme; kind: "ghost"; text: card.renamingSelf ? "Cancel" : "Rename"
                   onClicked: { card.renamingSelf = !card.renamingSelf; if (card.renamingSelf) { selfName.text = card.bt.name; selfName.focusInput() } } }
    }
    UiRow {
        visible: card.bt.present && card.bt.powered
        theme: card.theme; title: "Visible to other devices"
        subtitle: "So a phone can find this computer. Turns itself off after 3 minutes."
        Toggle { theme: card.theme; on: card.bt.discoverable; onToggled: card.actRequested(["bt", "discoverable", card.bt.discoverable ? "off" : "on"]) }
    }

    // ---- one device row
    component DevRow: ColumnLayout {
        id: drow
        required property var modelData
        readonly property bool busy: card.busy === modelData.mac
        readonly property bool open: card.openMac === modelData.mac
        Layout.fillWidth: true; spacing: 0
        Rectangle {
            Layout.fillWidth: true; implicitHeight: 52
            color: drow.modelData.connected ? Qt.rgba(1, 1, 1, 0.07) : (dh.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.03))
            MouseArea {
                id: dh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (card.busy !== "") return
                    if (!drow.modelData.paired) card.slowRequested(["bt", "pair", drow.modelData.mac], drow.modelData.mac)
                    else if (drow.modelData.connected) card.slowRequested(["bt", "disconnect", drow.modelData.mac], drow.modelData.mac)
                    else card.slowRequested(["bt", "connect", drow.modelData.mac], drow.modelData.mac)
                }
            }
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                spacing: 12
                Text { text: card.kindIcon(drow.modelData.kind); Layout.preferredWidth: 20; horizontalAlignment: Text.AlignHCenter
                       color: drow.modelData.connected ? card.theme.icon : card.theme.fg
                       font.family: card.theme.font; font.pixelSize: card.theme.size + 2 }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 0
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: drow.modelData.name; color: card.theme.bright
                           font.bold: drow.modelData.connected; font.family: card.theme.font; font.pixelSize: card.theme.size }
                    Text {
                        text: drow.busy ? "Working..."
                              : drow.modelData.blocked ? "Blocked"
                              : drow.modelData.connected ? "Connected" + (drow.modelData.battery >= 0 ? "  ·  battery " + drow.modelData.battery + "%" : "")
                              : drow.modelData.paired ? "Not connected: click to connect" : "Click to pair"
                        color: drow.busy || drow.modelData.connected ? card.theme.icon : card.theme.dim
                        font.family: card.theme.font; font.pixelSize: card.theme.size - 3
                    }
                }
                UiButton { visible: drow.modelData.paired; theme: card.theme; kind: "ghost"; text: drow.open ? "▴" : "⋯"
                           onClicked: card.openMac = drow.open ? "" : drow.modelData.mac }
            }
        }
        Rectangle {
            visible: drow.open
            Layout.fillWidth: true; implicitHeight: opts.implicitHeight + 20
            color: Qt.rgba(1, 1, 1, 0.05)
            ColumnLayout {
                id: opts
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
                spacing: 10
                RowLayout {
                    spacing: 10
                    Text { text: "Name"; Layout.preferredWidth: 140; color: card.theme.fg; font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                    UiInput { id: nameBox; theme: card.theme; implicitWidth: 220; maxLength: 40; placeholder: drow.modelData.name
                              onAccepted: if (text.trim() !== "") { card.actRequested(["bt", "rename", drow.modelData.mac, text.trim()]); text = "" } }
                    UiButton { theme: card.theme; kind: "ghost"; text: "Rename"
                               onClicked: if (nameBox.text.trim() !== "") { card.actRequested(["bt", "rename", drow.modelData.mac, nameBox.text.trim()]); nameBox.text = "" } }
                }
                RowLayout {
                    spacing: 10
                    Text { text: "Connect by itself"; Layout.preferredWidth: 140; color: card.theme.fg; font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                    Toggle { theme: card.theme; on: drow.modelData.trusted; onToggled: card.actRequested(["bt", "trust", drow.modelData.mac, drow.modelData.trusted ? "off" : "on"]) }
                    Item { Layout.preferredWidth: 20 }
                    Text { text: "Block it"; color: card.theme.fg; font.family: card.theme.font; font.pixelSize: card.theme.size - 1 }
                    Toggle { theme: card.theme; on: drow.modelData.blocked; onToggled: card.actRequested(["bt", "block", drow.modelData.mac, drow.modelData.blocked ? "off" : "on"]) }
                    Item { Layout.fillWidth: true }
                    UiButton { theme: card.theme; kind: card.confirmForget === drow.modelData.mac ? "danger" : "ghost"
                               text: card.confirmForget === drow.modelData.mac ? "Really forget?" : "Forget"
                               onClicked: {
                                   if (card.confirmForget === drow.modelData.mac) { card.confirmForget = ""; card.openMac = ""; card.actRequested(["bt", "forget", drow.modelData.mac]) }
                                   else card.confirmForget = drow.modelData.mac
                               } }
                }
                Text { text: drow.modelData.mac; color: card.theme.dim; font.family: card.theme.font; font.pixelSize: card.theme.size - 3 }
            }
        }
    }

    Text {
        visible: card.bt.powered && card.mine.length > 0
        text: "My devices"; color: card.theme.dim; font.bold: true
        font.family: card.theme.font; font.pixelSize: card.theme.size - 2
    }
    Repeater { model: card.bt.powered ? card.mine : []; delegate: DevRow {} }
    Text {
        visible: card.bt.powered && card.found.length > 0
        text: "Other devices nearby (click to pair)"; color: card.theme.dim; font.bold: true
        font.family: card.theme.font; font.pixelSize: card.theme.size - 2
    }
    Repeater { model: card.bt.powered ? card.found : []; delegate: DevRow {} }
    Text {
        visible: card.bt.powered && card.bt.devices.length === 0
        text: "No devices yet. Put a device in pairing mode and press Find new devices."; color: card.theme.dim
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }
}
