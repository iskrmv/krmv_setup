// VpnCard.qml - Settings > Network > VPN (scripts/vpn.sh): switch a VPN on / off, add one from a file
// (.ovpn = OpenVPN, .conf = WireGuard, e.g. from your VPN provider's website), remove one.
import QtQuick
import QtQuick.Layouts

UiCard {
    id: card
    property var vpns: []
    property string busy: ""                  // uuid being switched, or "import"
    property string msg: ""
    signal actRequested(var args)
    signal slowRequested(var args, string key)
    signal addRequested()                     // SettingsApp lists the files in a picker
    property string confirmDelete: ""

    icon: ""; title: "VPN"
    subtitle: vpns.length === 0 ? "No VPN yet. Get a .ovpn (OpenVPN) or .conf (WireGuard) file from your VPN provider, then press Add a VPN."
              : "Switch a VPN on to send your internet through it."

    UiBusyBar { Layout.fillWidth: true; theme: card.theme; running: card.busy !== "" }
    Text {
        visible: card.msg !== ""
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: card.msg; color: card.theme.icon
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }
    Repeater {
        model: card.vpns
        delegate: Rectangle {
            id: vrow
            required property var modelData
            Layout.fillWidth: true; implicitHeight: 52
            color: modelData.active ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.03)
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 0
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: vrow.modelData.name; color: card.theme.bright
                           font.bold: vrow.modelData.active; font.family: card.theme.font; font.pixelSize: card.theme.size }
                    Text { text: card.busy === vrow.modelData.uuid ? "Working..." : (vrow.modelData.active ? "On" : "Off") + "  ·  " + vrow.modelData.type
                           color: vrow.modelData.active || card.busy === vrow.modelData.uuid ? card.theme.icon : card.theme.dim
                           font.family: card.theme.font; font.pixelSize: card.theme.size - 3 }
                }
                UiButton { theme: card.theme; kind: card.confirmDelete === vrow.modelData.uuid ? "danger" : "ghost"
                           text: card.confirmDelete === vrow.modelData.uuid ? "Really remove?" : "Remove"
                           onClicked: {
                               if (card.confirmDelete === vrow.modelData.uuid) { card.confirmDelete = ""; card.actRequested(["vpn", "delete", vrow.modelData.uuid]) }
                               else card.confirmDelete = vrow.modelData.uuid
                           } }
                Toggle { theme: card.theme; on: vrow.modelData.active
                         onToggled: if (card.busy === "") card.slowRequested(["vpn", vrow.modelData.active ? "down" : "up", vrow.modelData.uuid], vrow.modelData.uuid) }
            }
        }
    }
    UiButton { theme: card.theme; icon: ""; text: "Add a VPN from a file..."; active: card.busy === ""; onClicked: card.addRequested() }
}
