// Fans.qml - the fans of an HP OMEN / Victus laptop in the bar: speed, temperature and the profile. The work is done by Omen Control
// (https://github.com/iskrmv/omen-control): this only asks the running app (omen-control --status) and tells it the profile.
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: f
    required property var theme
    property bool looking: false              // the popup is open: ask every two seconds, otherwise twice a minute
    property bool installed: false
    property var st: ({ running: false })
    property string msg: ""
    readonly property bool ok: st.running === true && st.ready === true
    readonly property string tip: {
        if (!st.running) return "Omen Control is not running"
        if (!st.ready) return "This laptop offers no fan control"
        const t = v => v === null || v === undefined ? "-" : Math.round(v) + " \u00b0C"
        const r = i => st.rpm ? st.rpm[i] + " RPM" : "-"
        const pad = s => (s + "          ").substring(0, 10)
        return "Fans\nCPU  " + pad(r(0)) + t(st.cpu_temp) + "\nGPU  " + pad(r(1)) + (st.gpu_asleep ? "asleep" : t(st.gpu_temp))
    }
    function pick(name) { msg = ""; setProc.command = ["omen-control", "--profile", name]; setProc.running = true }
    function openApp() { Quickshell.execDetached(["omen-control"]) }
    function startApp() { Quickshell.execDetached(["omen-control", "--background"]); soon.restart() }

    Process {
        running: true
        // before 0.6.0 it did not know --status and would open its window instead
        command: ["sh", "-c", "command -v omen-control >/dev/null || exit; v=$(omen-control --version | awk '{ print $2 }'); [ \"$(printf '%s\\n' 0.6.0 \"$v\" | sort -V | head -n1)\" = 0.6.0 ] && echo yes"]
        stdout: StdioCollector { onStreamFinished: { f.installed = text.trim() !== ""; if (f.installed) statProc.running = true } }
    }
    Process {
        id: statProc
        command: ["omen-control", "--status"]
        stdout: StdioCollector { onStreamFinished: { try { f.st = JSON.parse(text) } catch (e) { f.st = { running: false } } } }
    }
    Process {
        id: setProc
        stderr: StdioCollector { onStreamFinished: f.msg = text.trim() }
        onExited: soon.restart()
    }
    Timer { id: soon; interval: 500; onTriggered: statProc.running = true }
    Timer { interval: f.looking ? 2000 : (f.st.running ? 30000 : 6000); repeat: true; running: f.installed; onTriggered: statProc.running = true }
    onLookingChanged: if (looking && installed) statProc.running = true

    readonly property Component controls: Component {
        Column {
            spacing: 10
            UiSegment {
                visible: f.ok
                theme: f.theme
                current: f.st.profile || ""
                options: (f.st.profiles || []).filter(p => p.available || p.name === f.st.profile).map(p => ({ label: p.name === "performance" ? "Max" : p.label, value: p.name }))
                onPicked: v => f.pick(v)
            }
            Text {
                visible: f.msg !== ""
                width: 300; wrapMode: Text.Wrap
                text: f.msg; textFormat: Text.PlainText; color: f.theme.red
                font.family: f.theme.font; font.pixelSize: f.theme.size - 2
            }
            UiButton { theme: f.theme; text: f.st.running ? "Open Omen Control" : "Start Omen Control"; onClicked: f.st.running ? f.openApp() : f.startApp() }
        }
    }
}
