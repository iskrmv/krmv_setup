// SoundMixer.qml - Settings > Sound: outputs, microphones, apps that play now, and sound card modes (scripts/sound.sh).
//   - every output / microphone: click to use it, its own volume, mute, which socket (speakers / headphones), left-right balance
//   - every app that plays sound: its volume, mute, and which output it plays on (headphones for music, speakers for a call...)
//   - sound card modes: e.g. HDMI or analog, a Bluetooth headset's "good sound" (A2DP) or "with microphone" (HFP)
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: mix
    required property var theme
    property var sound: ({ outputs: [], inputs: [], cards: [], apps: [], defaultOutput: "", defaultInput: "", boost: false })
    signal actRequested(var args)

    Layout.fillWidth: true
    spacing: 16
    readonly property int maxVol: sound.boost ? 150 : 100
    property string openDev: ""               // the device whose details (socket, balance) are open

    // volume changes are sent at most every 120 ms while a slider is dragged
    property var pending: ({})
    function send(key, args) { const p = Object.assign({}, pending); p[key] = args; pending = p; flush.restart() }
    Timer { id: flush; interval: 120; onTriggered: { const p = mix.pending; mix.pending = ({}); for (const k in p) mix.actRequested(p[k]) } }
    function pct(v) { return Math.round(v * mix.maxVol) }

    component DevList: UiCard {
        id: dl
        property string kind: "output"          // output | input
        property var devs: []
        property string current: ""
        theme: mix.theme
        Text {
            visible: dl.devs.length === 0
            text: dl.kind === "output" ? "No output found." : "No microphone found."
            color: mix.theme.dim; font.family: mix.theme.font; font.pixelSize: mix.theme.size - 1
        }
        Repeater {
            model: dl.devs
            delegate: ColumnLayout {
                id: drow
                required property var modelData
                readonly property bool sel: modelData.name === dl.current
                readonly property bool open: mix.openDev === dl.kind + ":" + modelData.name
                property real live: -1                   // the slider while you drag it (the backend answers a bit later)
                Layout.fillWidth: true; spacing: 0
                Rectangle {
                    Layout.fillWidth: true; implicitHeight: 52
                    color: drow.sel ? Qt.rgba(1, 1, 1, 0.07) : (dhover.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(1, 1, 1, 0.02))
                    Rectangle { width: 3; height: parent.height; color: mix.theme.icon; visible: drow.sel }
                    MouseArea { id: dhover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (!drow.sel) mix.actRequested(["sound", "default", dl.kind, drow.modelData.name]) }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 16; rightMargin: 8 }
                        spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 0
                            Text { Layout.fillWidth: true; elide: Text.ElideRight; text: drow.modelData.desc
                                   color: drow.sel ? mix.theme.bright : mix.theme.fg; font.bold: drow.sel
                                   font.family: mix.theme.font; font.pixelSize: mix.theme.size }
                            Text { text: drow.sel ? "In use" : "Click to use it"
                                   color: drow.sel ? mix.theme.icon : mix.theme.dim
                                   font.family: mix.theme.font; font.pixelSize: mix.theme.size - 3 }
                        }
                        UiButton { theme: mix.theme; kind: drow.modelData.mute ? "danger" : "ghost"; text: drow.modelData.mute ? "Muted" : "Mute"
                                   onClicked: mix.actRequested(["sound", "mute", dl.kind, drow.modelData.name]) }
                        Slider { theme: mix.theme; Layout.preferredWidth: 180
                                 value: (drow.live >= 0 ? drow.live : drow.modelData.volume) / mix.maxVol
                                 onMoved: v => { drow.live = mix.pct(v); mix.send(dl.kind + drow.modelData.name, ["sound", "volume", dl.kind, drow.modelData.name, String(mix.pct(v))]); liveReset.restart() } }
                        Text { Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight
                               text: (drow.live >= 0 ? drow.live : drow.modelData.volume) + "%"; color: mix.theme.dim
                               font.family: mix.theme.font; font.pixelSize: mix.theme.size - 2 }
                        UiButton { theme: mix.theme; kind: "ghost"; text: drow.open ? "▴" : "⋯"
                                   onClicked: mix.openDev = drow.open ? "" : dl.kind + ":" + drow.modelData.name }
                    }
                    Timer { id: liveReset; interval: 2500; onTriggered: drow.live = -1 }
                }
                // details: socket + balance
                Rectangle {
                    visible: drow.open
                    Layout.fillWidth: true; implicitHeight: det.implicitHeight + 20
                    color: Qt.rgba(1, 1, 1, 0.05)
                    ColumnLayout {
                        id: det
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 12 }
                        spacing: 10
                        RowLayout {
                            visible: drow.modelData.ports.length > 1
                            spacing: 10
                            Text { text: "Socket"; color: mix.theme.fg; Layout.preferredWidth: 90; font.family: mix.theme.font; font.pixelSize: mix.theme.size - 1 }
                            UiSegment { theme: mix.theme; current: drow.modelData.port
                                        options: drow.modelData.ports.map(p => ({ label: p.desc + (p.available ? "" : " (not plugged in)"), value: p.name }))
                                        onPicked: v => mix.actRequested(["sound", "port", dl.kind, drow.modelData.name, v]) }
                        }
                        RowLayout {
                            visible: dl.kind === "output"
                            spacing: 10
                            Text { text: "Balance"; color: mix.theme.fg; Layout.preferredWidth: 90; font.family: mix.theme.font; font.pixelSize: mix.theme.size - 1 }
                            Text { text: "L"; color: mix.theme.dim; font.family: mix.theme.font; font.pixelSize: mix.theme.size - 2 }
                            Slider { theme: mix.theme; Layout.preferredWidth: 220
                                     value: (drow.modelData.balance + 100) / 200
                                     onMoved: v => mix.send("bal" + drow.modelData.name, ["sound", "balance", drow.modelData.name, String(Math.round(v * 200 - 100))]) }
                            Text { text: "R"; color: mix.theme.dim; font.family: mix.theme.font; font.pixelSize: mix.theme.size - 2 }
                            UiButton { theme: mix.theme; kind: "ghost"; text: "Center"; onClicked: mix.actRequested(["sound", "balance", drow.modelData.name, "0"]) }
                        }
                        Text { visible: drow.modelData.ports.length <= 1 && dl.kind === "input"
                               text: "Nothing more to set for this microphone."; color: mix.theme.dim
                               font.family: mix.theme.font; font.pixelSize: mix.theme.size - 2 }
                    }
                }
            }
        }
    }

    DevList {
        kind: "output"; devs: mix.sound.outputs; current: mix.sound.defaultOutput
        icon: ""; title: "Output"
        subtitle: "Where the sound goes. Apps that are playing move along."
        UiRow {
            theme: mix.theme; title: "Allow more than 100%"
            subtitle: "Up to 150% for quiet videos. Very loud volumes can sound distorted."
            Toggle { theme: mix.theme; on: mix.sound.boost; onToggled: mix.actRequested(["sound", "boost", mix.sound.boost ? "off" : "on"]) }
        }
    }
    DevList {
        kind: "input"; devs: mix.sound.inputs; current: mix.sound.defaultInput
        icon: ""; title: "Microphone"
        subtitle: "Which microphone apps hear, and how loud."
    }

    UiCard {
        theme: mix.theme
        icon: ""; title: "Apps playing now"
        subtitle: "Each app's own volume, and where it plays. (The bar's volume popup remembers app volumes for next time.)"
        Text {
            visible: mix.sound.apps.length === 0
            text: "No app is playing sound right now."; color: mix.theme.dim
            font.family: mix.theme.font; font.pixelSize: mix.theme.size - 1
        }
        Repeater {
            model: mix.sound.apps
            delegate: Rectangle {
                id: arow
                required property var modelData
                property real live: -1
                Layout.fillWidth: true; implicitHeight: 56
                color: Qt.rgba(1, 1, 1, 0.03)
                RowLayout {
                    anchors { fill: parent; leftMargin: 16; rightMargin: 8 }
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: arow.modelData.name; color: mix.theme.bright
                               font.family: mix.theme.font; font.pixelSize: mix.theme.size }
                        Text { Layout.fillWidth: true; elide: Text.ElideRight; text: arow.modelData.media; color: mix.theme.dim
                               font.family: mix.theme.font; font.pixelSize: mix.theme.size - 3 }
                    }
                    UiSegment {
                        visible: mix.sound.outputs.length > 1
                        theme: mix.theme; current: arow.modelData.output
                        options: mix.sound.outputs.map(o => ({ label: o.desc.length > 18 ? o.desc.substring(0, 17) + "…" : o.desc, value: o.name }))
                        onPicked: v => mix.actRequested(["sound", "app-move", String(arow.modelData.id), v])
                    }
                    UiButton { theme: mix.theme; kind: arow.modelData.mute ? "danger" : "ghost"; text: arow.modelData.mute ? "Muted" : "Mute"
                               onClicked: mix.actRequested(["sound", "app-mute", String(arow.modelData.id)]) }
                    Slider { theme: mix.theme; Layout.preferredWidth: 150
                             value: (arow.live >= 0 ? arow.live : arow.modelData.volume) / mix.maxVol
                             onMoved: v => { arow.live = mix.pct(v); mix.send("app" + arow.modelData.id, ["sound", "app-volume", String(arow.modelData.id), String(mix.pct(v))]); aReset.restart() } }
                    Text { Layout.preferredWidth: 44; horizontalAlignment: Text.AlignRight
                           text: (arow.live >= 0 ? arow.live : arow.modelData.volume) + "%"; color: mix.theme.dim
                           font.family: mix.theme.font; font.pixelSize: mix.theme.size - 2 }
                }
                Timer { id: aReset; interval: 2500; onTriggered: arow.live = -1 }
            }
        }
    }

    UiCard {
        visible: mix.sound.cards.length > 0
        theme: mix.theme
        icon: ""; title: "Sound card modes"
        subtitle: "Most people never need this. HDMI or the built-in speakers; for a Bluetooth headset: good sound (A2DP) or with its microphone (HFP / HSP)."
        Repeater {
            model: mix.sound.cards
            delegate: UiRow {
                id: crow
                required property var modelData
                theme: mix.theme; title: modelData.desc
                subtitle: { for (const p of modelData.profiles) if (p.name === modelData.active) return "Now: " + p.desc; return "" }
                UiButton {
                    theme: mix.theme; text: "Change..."
                    onClicked: mix.pickProfile(crow.modelData)
                }
            }
        }
    }
    signal profilePickRequested(var card)
    function pickProfile(card) { profilePickRequested(card) }
}
