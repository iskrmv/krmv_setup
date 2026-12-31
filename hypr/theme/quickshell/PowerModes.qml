// PowerModes.qml - power saver / balanced / performance (power-profiles-daemon). "Performance" is only there when the computer has it.
import QtQuick
import Quickshell.Services.UPower

UiSegment {
    current: PowerProfiles.profile
    options: [ { label: "Saver", value: PowerProfile.PowerSaver }, { label: "Balanced", value: PowerProfile.Balanced } ]
             .concat(PowerProfiles.hasPerformanceProfile ? [ { label: "Performance", value: PowerProfile.Performance } ] : [])
    onPicked: v => PowerProfiles.profile = v
}
