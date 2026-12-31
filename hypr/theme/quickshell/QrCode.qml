// QrCode.qml - draws a QR code. rows: one string per line, "#" = a black cell (what qrencode prints)
import QtQuick

Rectangle {
    id: q
    property var rows: []
    property int size: 212
    implicitWidth: size; implicitHeight: size
    color: "white"
    onRowsChanged: cv.requestPaint()
    Canvas {
        id: cv
        anchors.centerIn: parent
        readonly property int n: q.rows.length
        readonly property int cell: n > 0 ? Math.floor(q.size / (n + 6)) : 1       // at least three empty cells around it: scanners need that
        width: n * cell; height: n * cell
        onNChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.fillStyle = "white"; c.fillRect(0, 0, width, height)
            c.fillStyle = "black"
            for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.rows[y].charAt(x) === "#") c.fillRect(x * cell, y * cell, cell, cell)
        }
    }
}
