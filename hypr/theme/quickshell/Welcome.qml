// Welcome.qml - the window of the first login: keyboard, Wi-Fi, colours and the main shortcuts. Everything in it is also in Settings,
// and it is the same code: this window only shows parts of SettingsApp.qml (app) one after the other.
// Again: qs -p <shell.qml> ipc call welcome open      (or the button in Settings > System)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: w
    required property var theme
    required property var app                   // the Settings app: its functions and what it knows
    property bool ethernet: false
    property bool open: false
    property int step: 0
    readonly property string mark: Quickshell.env("HOME") + "/.local/state/krmv-setup/welcomed"
    readonly property var steps: [
        { icon: "\uf11c", title: "Keyboard", desc: "The languages you type in. ALT + SHIFT switches between them.", page: 4 },
        { icon: "\uf1eb", title: "Internet", desc: "", page: 2 },
        { icon: "\uf1fc", title: "Look", desc: "", page: 1 },
        { icon: "\uf0e7", title: "Shortcuts", desc: "SUPER is the key with the Windows logo.", page: 8 }
    ]
    // the shortcuts that are worth knowing on the first day, with the keys they really have
    readonly property var main: ["launcher", "terminal", "files", "browser", "overview", "settings", "shot-region", "clipboard", "lock", "cheatsheet"]
    readonly property var keys: main.map(id => app.binds.find(b => b.id === id)).filter(b => b)

    function show() { step = 0; open = true; enter() }
    function enter() { app.page = steps[step].page; app.pageEntered() }
    function go(d) { if (step + d >= steps.length) { finish(); return } step = Math.max(0, step + d); enter() }
    function finish() { open = false; app.page = 0; Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && : > \"$1\"", "sh", mark]) }

    Process {
        running: true
        command: ["sh", "-c", "[ -e \"$1\" ] || echo first", "sh", w.mark]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "first") firstTimer.start() }
    }
    Timer { id: firstTimer; interval: 1800; onTriggered: w.show() }              // the bar and the wallpaper come first
    Timer { interval: 4000; repeat: true; running: w.open; onTriggered: w.app.refresh() }
    Timer { interval: 10000; repeat: true; running: w.open && w.step === 1 && w.app.joiningSsid === ""; onTriggered: w.app.loadWifi(false) }
    IpcHandler {
        target: "welcome"
        function open(): void { w.show() }
    }

    PanelWindow {
        screen: { const f = Hyprland.focusedMonitor; return Quickshell.screens.find(s => f && s.name === f.name) || Quickshell.screens[0] }
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "krmv-ui"
        WlrLayershell.keyboardFocus: w.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"
        visible: rev.alive
        Reveal { id: rev; theme: w.theme; open: w.open; from: 0.96 }
        Shortcut { sequence: "Escape"; enabled: !picker.showing; onActivated: w.finish() }

        Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.35 * rev.v }
        MouseArea { anchors.fill: parent }

        Rectangle {
            id: box
            anchors.centerIn: parent
            width: Math.min(820, parent.width - 40); height: Math.min(600, parent.height - 40)
            color: Qt.alpha(w.theme.bg, 0.98)
            border.width: 1; border.color: w.theme.muted
            opacity: rev.v; scale: rev.scale; layer.enabled: rev.busy; layer.smooth: true; transform: Translate { y: rev.dy }

            // ---- left: where you are
            Rectangle {
                id: side
                width: 220; height: parent.height
                color: Qt.rgba(0, 0, 0, 0.20)
                Column {
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                    spacing: 6
                    Text { text: "\uf303"; color: w.theme.icon; font.family: w.theme.font; font.pixelSize: 34 }
                    Item { width: 1; height: 6 }
                    Text { text: "Welcome"; color: w.theme.bright; font.bold: true; font.family: w.theme.font; font.pixelSize: w.theme.size + 8 }
                    Item { width: 1; height: 18 }
                    Repeater {
                        model: w.steps
                        delegate: Item {
                            id: si
                            required property var modelData
                            required property int index
                            width: 172; height: 34
                            Rectangle { x: -24; width: 3; height: parent.height; visible: si.index === w.step; color: w.theme.icon }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: si.index < w.step ? "\uf00c" : si.modelData.icon
                                   color: si.index <= w.step ? w.theme.icon : w.theme.dim; font.family: w.theme.font; font.pixelSize: w.theme.size }
                            Text { x: 30; anchors.verticalCenter: parent.verticalCenter; text: si.modelData.title
                                   color: si.index === w.step ? w.theme.bright : w.theme.dim; font.bold: si.index === w.step
                                   font.family: w.theme.font; font.pixelSize: w.theme.size }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { w.step = si.index; w.enter() } }
                        }
                    }
                }
            }

            // ---- right: the step
            Item {
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: foot.top; leftMargin: 28; rightMargin: 28; topMargin: 26; bottomMargin: 14 }
                Text { id: head; text: w.steps[w.step].title; color: w.theme.bright; font.bold: true; font.family: w.theme.font; font.pixelSize: w.theme.size + 6 }
                Text { id: sub; anchors.top: head.bottom; anchors.topMargin: 4; width: parent.width; visible: text !== ""; wrapMode: Text.Wrap
                       text: w.steps[w.step].desc; color: w.theme.dim; font.family: w.theme.font; font.pixelSize: w.theme.size - 1 }
                Flickable {
                    id: flick
                    anchors { left: parent.left; right: parent.right; top: sub.visible ? sub.bottom : head.bottom; bottom: parent.bottom; topMargin: 18 }
                    contentHeight: body.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                    Loader {
                        id: body
                        width: flick.width
                        sourceComponent: [keyboardStep, internetStep, lookStep, keysStep][w.step]
                        onLoaded: { flick.contentY = 0; if (w.theme.motion) stepIn.restart() }
                        NumberAnimation { id: stepIn; target: body; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
                    }
                }
            }
            RowLayout {
                id: foot
                anchors { left: side.right; right: parent.right; bottom: parent.bottom; margins: 22; leftMargin: 28; rightMargin: 28 }
                spacing: 10
                UiButton { theme: w.theme; kind: "ghost"; text: "Skip"; visible: w.step < w.steps.length - 1; onClicked: w.finish() }
                Item { Layout.fillWidth: true }
                UiButton { theme: w.theme; text: "Back"; visible: w.step > 0; onClicked: w.go(-1) }
                UiButton { theme: w.theme; kind: "primary"; text: w.step === w.steps.length - 1 ? "Done" : "Next"; onClicked: w.go(1) }
            }

            PickerDialog { id: picker; theme: w.theme; onPicked: v => w.app.act(["layout", "add", v]) }
        }
    }

    Component {
        id: keyboardStep
        ColumnLayout {
            spacing: 14
            Flow {
                Layout.fillWidth: true; spacing: 8
                Repeater {
                    model: w.app.st.layouts.split(",").filter(x => x !== "")
                    delegate: UiButton {
                        required property var modelData
                        readonly property bool last: w.app.st.layouts.split(",").filter(x => x !== "").length <= 1
                        theme: w.theme; text: modelData + (last ? "" : "   \u2715"); active: !last
                        onClicked: w.app.act(["layout", "remove", modelData])
                    }
                }
                UiButton {
                    theme: w.theme; kind: "primary"; text: "Add a language..."
                    onClicked: w.app.callApi(["layout", "available"], t => picker.open("Add a language", w.app.parse(t, []).map(n => ({ label: n, value: n })), { hint: "us, ru, de, fr, uz, tr ..." }))
                }
            }
            UiInput { Layout.fillWidth: true; theme: w.theme; placeholder: "Try it here" }
        }
    }
    Component {
        id: internetStep
        ColumnLayout {
            spacing: 14
            Text {
                visible: w.ethernet
                text: "\uf00c  Connected with a cable"; color: w.theme.icon
                font.family: w.theme.font; font.pixelSize: w.theme.size
            }
            WifiCard {
                theme: w.theme
                radio: w.app.st.wifiRadio !== false
                list: w.app.wifiList; scanning: w.app.scanning; joining: w.app.joiningSsid
                msg: w.app.joinMsg; msgSsid: w.app.joinMsgSsid; needPassword: w.app.joinNeedPw
                onJoinRequested: (ssid, pass) => w.app.joinWifi(ssid, pass)
                onPowerRequested: on => w.app.wifiAct(["power", on ? "on" : "off"])
                onDownRequested: uuid => w.app.wifiAct(["down", uuid])
                onForgetRequested: uuid => w.app.wifiAct(["forget", uuid])
                onAutoRequested: (uuid, on) => w.app.wifiAct(["auto", uuid, on ? "yes" : "no"])
                onScanRequested: w.app.loadWifi(true)
            }
        }
    }
    Component {
        id: lookStep
        ColumnLayout {
            spacing: 16
            Palettes { id: pal }
            GridLayout {
                Layout.fillWidth: true
                columns: 3; columnSpacing: 10; rowSpacing: 10
                Repeater {
                    model: pal.order
                    delegate: Rectangle {
                        id: sw
                        required property string modelData
                        readonly property var p: pal.presets[modelData]
                        readonly property bool on: w.app.st.appearance.palette === modelData
                        Layout.fillWidth: true; implicitHeight: 74
                        color: p.bg
                        border.width: on ? 2 : 1; border.color: on ? w.theme.icon : (sa.containsMouse ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.14))
                        Text { x: 12; y: 12; text: sw.p.name; color: sw.p.bright; font.bold: true; font.family: w.theme.font; font.pixelSize: w.theme.size - 2 }
                        Row {
                            x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 14; spacing: 5
                            Repeater { model: ["icon", "blue", "purple", "red", "yellow"]
                                       delegate: Rectangle { required property string modelData; width: 20; height: 10; color: sw.p[modelData] } }
                        }
                        MouseArea { id: sa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: w.app.act(["appearance", "set", "palette", sw.modelData]) }
                    }
                }
            }
            RowLayout {
                spacing: 10
                UiButton { theme: w.theme; icon: "\uf03e"; text: "Next wallpaper"; onClicked: Quickshell.execDetached(["sh", Quickshell.env("HOME") + "/.config/hypr/scripts/wallpaper.sh", "next"]) }
                Text { text: "More in Settings, Appearance"; color: w.theme.dim; font.family: w.theme.font; font.pixelSize: w.theme.size - 2 }
            }
        }
    }
    Component {
        id: keysStep
        Column {
            spacing: 4
            Repeater {
                model: w.keys
                delegate: Item {
                    id: kr
                    required property var modelData
                    width: parent ? parent.width : 0; height: 36
                    Row {
                        anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Repeater {
                            model: kr.modelData.keys.split(" + ")
                            delegate: Rectangle {
                                required property string modelData
                                width: Math.max(28, kt.implicitWidth + 16); height: 26
                                color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                                Text { id: kt; anchors.centerIn: parent; text: ({ Return: "Enter", slash: "/", period: ".", grave: "`", space: "Space" })[parent.modelData] || parent.modelData
                                       color: w.theme.bright; font.family: w.theme.font; font.pixelSize: w.theme.size - 2 }
                            }
                        }
                    }
                    Text { x: 230; anchors.verticalCenter: parent.verticalCenter; text: kr.modelData.desc; color: w.theme.fg; font.family: w.theme.font; font.pixelSize: w.theme.size }
                }
            }
        }
    }
}
