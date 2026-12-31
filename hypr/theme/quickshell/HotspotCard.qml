// HotspotCard.qml - Settings > Network > Hotspot (scripts/hotspot.sh): share the internet of a cable or a USB phone over Wi-Fi.
import QtQuick
import QtQuick.Layouts

UiCard {
    id: card
    property var st: ({ possible: false, on: false, name: "", password: "" })
    property bool busy: false
    property string msg: ""
    property bool good: true
    property bool edit: false
    signal ask(var args)                      // on | off | set <name> <password>

    icon: "\uf1eb"; title: "Hotspot"
    subtitle: "Shares the internet of a cable or a USB phone over Wi-Fi"
    onStChanged: if (st.on && !qr.shown) { qr.show("--hotspot"); qr.shown = true } else if (!st.on) { qr.clear(); qr.shown = false }

    UiRow {
        theme: card.theme; title: card.st.name || "Hotspot"
        subtitle: card.st.possible ? "" : "This Wi-Fi card cannot share"
        Row {
            spacing: 14
            UiButton { visible: card.st.possible && !card.edit; theme: card.theme; kind: "ghost"; text: "Change"
                       onClicked: { nameIn.text = card.st.name; passIn.text = card.st.password; card.edit = true } }
            Toggle { anchors.verticalCenter: parent.verticalCenter; theme: card.theme; on: card.st.on; opacity: card.st.possible && !card.busy ? 1 : 0.4
                     onToggled: if (card.st.possible && !card.busy) card.ask([card.st.on ? "off" : "on"]) }
        }
    }
    UiBusyBar { Layout.fillWidth: true; theme: card.theme; running: card.busy }
    RowLayout {
        visible: card.edit
        Layout.fillWidth: true; spacing: 8
        UiInput { id: nameIn; Layout.fillWidth: true; theme: card.theme; placeholder: "Name"; maxLength: 32; onNext: passIn.focusInput(); onAccepted: passIn.focusInput() }
        UiInput { id: passIn; Layout.fillWidth: true; theme: card.theme; placeholder: "Password (8 or more)"; maxLength: 63; onNext: nameIn.focusInput(); onAccepted: save.clicked() }
        UiButton { id: save; theme: card.theme; kind: "primary"; text: "Save"; active: !card.busy; onClicked: { card.edit = false; qr.shown = false; card.ask(["set", nameIn.text, passIn.text]) } }
        UiButton { theme: card.theme; text: "Cancel"; onClicked: card.edit = false }
    }
    Text {
        visible: card.msg !== ""
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: card.msg; textFormat: Text.PlainText; color: card.good ? card.theme.icon : card.theme.red
        font.family: card.theme.font; font.pixelSize: card.theme.size - 1
    }
    WifiQr { id: qr; property bool shown: false; visible: card.st.on && !card.edit; Layout.fillWidth: true; theme: card.theme }
}
