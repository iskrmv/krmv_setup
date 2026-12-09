// PickerDialog.qml - a search-and-pick list inside the Settings window (a Quickshell replacement for rofi lists).
//   picker.open("Title", items, { hint: "...", fontPreview: true })    items: [{ label: "Name", value: anything, family: "Font" }]
//   signal picked(var value)
// Type to search: names that START with the letters come first, then a later word starting with them, then anywhere inside,
// then a loose match (the letters in order). Up / Down move, Enter picks, Escape closes, a click picks.
import QtQuick
import QtQuick.Layouts

Item {
    id: dlg
    required property var theme
    property string title: ""
    property string hint: ""
    property bool fontPreview: false
    property var all: []
    property var shown: []
    property alias query: input.text                      // the text in the search box (can also be preset)
    signal picked(var value)
    visible: false
    anchors.fill: parent
    z: 50

    function open(t, items, opts) {
        title = t; all = items || []
        hint = (opts && opts.hint) || ""
        fontPreview = !!(opts && opts.fontPreview)
        input.text = ""
        refilter()
        visible = true
        input.forceActiveFocus()
    }
    function close() { visible = false }

    // 0 = best. -1 = no match
    function rank(label, q) {
        const l = label.toLowerCase()
        if (q === "") return 4
        if (l.startsWith(q)) return 0
        if (l.indexOf(" " + q) >= 0 || l.indexOf("-" + q) >= 0) return 1
        if (l.indexOf(q) >= 0) return 2
        let i = 0
        for (let c = 0; c < l.length && i < q.length; c++) if (l[c] === q[i]) i++
        return i === q.length ? 3 : -1
    }
    function refilter() {
        const q = input.text.trim().toLowerCase()
        const buckets = [[], [], [], [], []]
        for (let i = 0; i < all.length; i++) {
            const r = rank(all[i].label, q)
            if (r >= 0) buckets[r].push(all[i])
        }
        for (let b = 0; b < 3; b++) buckets[b].sort((x, y) => x.label.length - y.label.length)    // shorter (closer to what you typed) first
        shown = [].concat(buckets[0], buckets[1], buckets[2], buckets[3], buckets[4])
        list.currentIndex = shown.length > 0 ? 0 : -1
    }

    // dim the window behind, click outside closes
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); MouseArea { anchors.fill: parent; onClicked: dlg.close() } }

    Rectangle {
        id: card
        width: Math.min(460, parent.width - 40)
        height: Math.min(parent.height - 60, 120 + Math.min(10, Math.max(1, dlg.shown.length)) * 38)
        anchors.centerIn: parent
        color: dlg.theme.surface
        border.color: dlg.theme.muted; border.width: 1
        MouseArea { anchors.fill: parent }                // clicks inside do not reach the dimmed backdrop

        ColumnLayout {
            anchors { fill: parent; margins: 14 }
            spacing: 10
            Text {
                text: dlg.title; color: dlg.theme.icon; font.bold: true
                font.family: dlg.theme.font; font.pixelSize: dlg.theme.size + 1
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                color: Qt.rgba(1, 1, 1, 0.06); border.color: dlg.theme.icon; border.width: 1
                TextInput {
                    id: input
                    anchors.fill: parent; anchors.margins: 9
                    color: dlg.theme.fg; clip: true; selectByMouse: true
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: dlg.theme.font; font.pixelSize: dlg.theme.size
                    onTextChanged: dlg.refilter()
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) { dlg.close(); event.accepted = true }
                        else if (event.key === Qt.Key_Down) { list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1); event.accepted = true }
                        else if (event.key === Qt.Key_Up) { list.currentIndex = Math.max(0, list.currentIndex - 1); event.accepted = true }
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (list.currentIndex >= 0 && list.currentIndex < dlg.shown.length) { dlg.picked(dlg.shown[list.currentIndex].value); dlg.close() }
                            event.accepted = true
                        }
                    }
                    Text {
                        visible: input.text === ""
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        text: "Type to search"; color: dlg.theme.dim
                        font.family: dlg.theme.font; font.pixelSize: dlg.theme.size
                    }
                }
            }
            ListView {
                id: list
                Layout.fillWidth: true; Layout.fillHeight: true
                clip: true; model: dlg.shown; currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: ListView.view.width; height: 38
                    color: ListView.isCurrentItem ? Qt.rgba(1, 1, 1, 0.10) : (rowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                    Text {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
                        text: row.modelData.label; elide: Text.ElideRight
                        color: row.ListView.isCurrentItem ? dlg.theme.icon : dlg.theme.fg
                        font.family: dlg.fontPreview && row.modelData.family ? row.modelData.family : dlg.theme.font
                        font.pixelSize: dlg.theme.size + (dlg.fontPreview ? 2 : 0)
                    }
                    MouseArea {
                        id: rowMa; anchors.fill: parent; hoverEnabled: true
                        onClicked: { dlg.picked(row.modelData.value); dlg.close() }
                    }
                }
            }
            Text {
                visible: dlg.shown.length === 0
                Layout.fillWidth: true; text: "Nothing matches"; color: dlg.theme.dim
                font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 1
            }
            Text {
                visible: dlg.hint !== ""
                Layout.fillWidth: true; wrapMode: Text.Wrap; text: dlg.hint; color: dlg.theme.dim
                font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 2
            }
        }
    }
}
