// PickerDialog.qml - a search-and-pick list inside the Settings window (a Quickshell replacement for rofi lists).
//   picker.open("Title", items, { hint: "...", fontPreview: true })    items: [{ label: "Name", value: anything, family: "Font" }]
//                                  more per item: icon: "name" (then every row has room for a picture), section: "Heading" (shown while nothing is typed)
//                                  { commands: true } offers what you typed as a program of your own: "cmd:..." or "term:..." (in the terminal)
//   signal picked(var value)
// Type to search: names that START with the letters come first, then a later word starting with them, then anywhere inside,
// then a loose match (the letters in order). Up / Down move, Enter picks, Escape closes, a click picks.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: dlg
    required property var theme
    property string title: ""
    property string hint: ""
    property bool fontPreview: false
    property bool icons: false
    property bool commands: false
    property var all: []
    property var shown: []
    property alias query: input.text                      // the text in the search box (can also be preset)
    signal picked(var value)
    visible: rev.alive
    readonly property bool showing: rev.open
    Reveal { id: rev; theme: dlg.theme; showMs: 150; hideMs: 90; from: 0.95 }
    anchors.fill: parent
    z: 50

    function open(t, items, opts) {
        title = t; all = items || []
        hint = (opts && opts.hint) || ""
        fontPreview = !!(opts && opts.fontPreview)
        commands = !!(opts && opts.commands)
        icons = all.some(x => x.icon !== undefined)
        input.text = ""
        refilter()
        rev.open = true
        input.forceActiveFocus()
    }
    function close() { rev.open = false }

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
        const own = input.text.trim()
        if (commands && own !== "") shown = shown.concat([{ label: "Run  " + own, value: "cmd:" + own, icon: "" }, { label: "Run in the terminal  " + own, value: "term:" + own, icon: "" }])
        list.currentIndex = shown.length > 0 ? 0 : -1
    }

    // dim the window behind, click outside closes
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55); opacity: rev.v; MouseArea { anchors.fill: parent; enabled: rev.open; onClicked: dlg.close() } }

    Rectangle {
        id: card
        width: Math.min(460, parent.width - 40)
        // the top edge stays where it is; the list below it gets shorter and longer (like the launcher), so the search box never moves
        function heightFor(n) { return Math.min(parent.height - 60, 120 + (hintText.visible ? hintText.implicitHeight + 10 : 0) + Math.min(10, Math.max(1, n)) * 38) }
        height: heightFor(dlg.shown.length)
        Behavior on height { enabled: dlg.theme.motion && rev.open && !rev.busy; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - heightFor(dlg.all.length)) / 2)
        clip: true
        opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }
        color: Qt.alpha(dlg.theme.surface, 1)            // solid: the page behind it must not shine through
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
                        if (!rev.open) { event.accepted = true; return }         // already closing: do not pick twice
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
                visible: dlg.shown.length > 0
                clip: true; model: dlg.shown; currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool now: modelData.now === true
                    // the heading of a section belongs to its first row
                    readonly property string heading: input.text.trim() === "" && modelData.section && (index === 0 || dlg.shown[index - 1].section !== modelData.section) ? modelData.section : ""
                    width: ListView.view.width; height: heading !== "" ? 64 : 38
                    color: "transparent"
                    Text {
                        visible: row.heading !== ""
                        x: 10; y: 6; text: row.heading; color: dlg.theme.dim
                        font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 2
                    }
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 38
                        color: row.ListView.isCurrentItem ? Qt.rgba(1, 1, 1, 0.10) : (rowMa.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                        AppIcon { id: pic; visible: dlg.icons; theme: dlg.theme; icon: row.modelData.icon || ""; size: 20; x: 10; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            anchors { left: parent.left; right: tick.left; verticalCenter: parent.verticalCenter; leftMargin: dlg.icons ? 42 : 10; rightMargin: 10 }
                            text: row.modelData.label; elide: Text.ElideRight; textFormat: Text.PlainText
                            color: row.ListView.isCurrentItem ? dlg.theme.icon : dlg.theme.fg
                            font.family: dlg.fontPreview && row.modelData.family ? row.modelData.family : dlg.theme.font
                            font.pixelSize: dlg.theme.size + (dlg.fontPreview ? 2 : 0)
                        }
                        Text { id: tick; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: row.now ? "\uf00c" : ""; color: dlg.theme.icon
                               font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 1 }
                    }
                    MouseArea {
                        id: rowMa; anchors.fill: parent; hoverEnabled: true; enabled: rev.open
                        onClicked: { dlg.picked(row.modelData.value); dlg.close() }
                    }
                }
            }
            Text {
                visible: dlg.shown.length === 0
                Layout.fillWidth: true; Layout.fillHeight: true; text: "Nothing matches"; color: dlg.theme.dim
                font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 1
            }
            Text {
                id: hintText
                visible: dlg.hint !== ""
                Layout.fillWidth: true; wrapMode: Text.Wrap; text: dlg.hint; color: dlg.theme.dim
                font.family: dlg.theme.font; font.pixelSize: dlg.theme.size - 2
            }
        }
    }
}
