// WifiQr.qml - a QR code of a saved Wi-Fi network: point the phone's camera at it and it is connected.
//   show(ssid)  asks scripts/wifi.sh (the password comes from NetworkManager and is not written to a file)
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

    Rectangle {
        visible: q.data_.ok === true
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 212; implicitHeight: 212
        color: "white"
        Canvas {
            id: cv
            anchors.centerIn: parent
            readonly property int n: q.data_.rows.length
            readonly property int cell: n > 0 ? Math.floor(212 / (n + 6)) : 1       // at least three empty cells around it: scanners need that
            width: n * cell; height: n * cell
            onNChanged: requestPaint()
            Connections { target: q; function onData_Changed() { cv.requestPaint() } }
            onPaint: {
                const c = getContext("2d")
                c.fillStyle = "white"; c.fillRect(0, 0, width, height)
                c.fillStyle = "black"
                for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.data_.rows[y].charAt(x) === "#") c.fillRect(x * cell, y * cell, cell, cell)
            }
        }
    }
    Text {
        Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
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
