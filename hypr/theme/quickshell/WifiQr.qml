// WifiQr.qml - a QR code of a saved Wi-Fi network: point the phone's camera at it and it is connected.
//   show(ssid)  ("--hotspot" = our own hotspot) asks scripts/wifi.sh (the password comes from NetworkManager and is not written to a file)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: q
    required property var theme
    property string ssid: ""
    property var data_: ({ ok: false, msg: "", password: "", rows: [] })
    spacing: 10

    function show(name) { ssid = name; data_ = { ok: false, msg: "", password: "", rows: [] }; proc.running = false; proc.running = true }
    function clear() { ssid = ""; data_ = { ok: false, msg: "", password: "", rows: [] } }

    Process {
        id: proc
        command: ["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/wifi.sh", "qr", q.ssid]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") { try { q.data_ = JSON.parse(text) } catch (e) { console.warn("wifi qr: " + e) } } }
    }

    QrCode {
        visible: q.data_.ok === true
        Layout.alignment: Qt.AlignHCenter
        rows: q.data_.rows || []
    }
    Text {
        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
        visible: q.ssid.charAt(0) !== "-"
        text: q.ssid; color: q.theme.bright; font.bold: true; textFormat: Text.PlainText
        font.family: q.theme.font; font.pixelSize: q.theme.size
    }
    Text {
        visible: text !== ""
        Layout.fillWidth: true; Layout.topMargin: -6; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WrapAnywhere
        text: q.data_.ok ? q.data_.password : q.data_.msg
        textFormat: Text.PlainText
        color: q.data_.ok ? q.theme.dim : q.theme.red
        font.family: q.theme.font; font.pixelSize: q.theme.size - 1
    }
}
