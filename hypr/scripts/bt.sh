#!/bin/sh
# bt.sh - Bluetooth for Settings > Devices > Bluetooth (bluetoothctl / BlueZ).
#   bt.sh state                    JSON: {present, powered, discoverable, name, devices: [{mac, name, paired, connected, trusted, blocked, battery, kind}]}
#   bt.sh power on|off             (on also lifts a soft block, e.g. after airplane mode)
#   bt.sh discoverable on|off      other devices can find this computer (for 3 minutes)
#   bt.sh scan                     look for new devices for 10 seconds
#   bt.sh pair <mac>               pair + trust + connect (prints {"ok":..,"msg":..}); PIN codes are asked by blueman's dialog
#   bt.sh connect|disconnect <mac> (prints {"ok":..,"msg":..})
#   bt.sh trust <mac> on|off       connect by itself when it is near
#   bt.sh block <mac> on|off       never let it connect
#   bt.sh rename <mac> <name>      the name shown for that device
#   bt.sh name <name>              the name of THIS computer
#   bt.sh forget <mac>
# Every bluetoothctl call has a time limit, so Settings never hangs on a device that does not answer.
bc() { t="$1"; shift; timeout "$t" bluetoothctl "$@" 2>&1; }
answer() { jq -n -c --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }
valid_mac() { printf '%s' "$1" | grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$' || { answer false "Not a device address."; exit 1; }; }
dev_path() { echo "/org/bluez/hci0/dev_$(printf '%s' "$1" | tr ':' '_' | tr 'a-f' 'A-F')"; }

state() {
  show="$(bc 5 show)"
  if ! printf '%s' "$show" | grep -q '^Controller'; then
    echo '{"present":false,"powered":false,"discoverable":false,"name":"","devices":[]}'; return
  fi
  pw=false; printf '%s' "$show" | grep -q 'Powered: yes' && pw=true
  ds=false; printf '%s' "$show" | grep -q 'Discoverable: yes' && ds=true
  name="$(printf '%s' "$show" | sed -n 's/^[[:space:]]*Alias: //p' | head -n1)"
  bc 5 devices | awk '$1 == "Device" { print $2 }' | while read -r mac; do
    i="$(bc 4 info "$mac")"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$mac" \
      "$(printf '%s' "$i" | sed -n 's/^[[:space:]]*Alias: //p' | head -n1)" \
      "$(printf '%s' "$i" | grep -c 'Paired: yes')" "$(printf '%s' "$i" | grep -c 'Connected: yes')" \
      "$(printf '%s' "$i" | grep -c 'Trusted: yes')" "$(printf '%s' "$i" | grep -c 'Blocked: yes')" \
      "$(printf '%s' "$i" | sed -n 's/.*Battery Percentage: .*(\([0-9]*\)).*/\1/p' | head -n1)" \
      "$(printf '%s' "$i" | sed -n 's/^[[:space:]]*Icon: //p' | head -n1)"
  done | jq -R -s -c --argjson pw "$pw" --argjson ds "$ds" --arg name "$name" '
    { present: true, powered: $pw, discoverable: $ds, name: $name,
      devices: (split("\n") | map(select(length > 0) | split("\t")
        | { mac: .[0], name: (if .[1] == "" then .[0] else .[1] end), paired: (.[2] != "0"), connected: (.[3] != "0"),
            trusted: (.[4] != "0"), blocked: (.[5] != "0"), battery: (.[6] | tonumber? // -1), kind: (.[7] // "") })
        | sort_by([ (if .connected then 0 elif .paired then 1 else 2 end), .name ])) }'
}

case "${1:-state}" in
  state) state ;;
  power)
    if [ "$2" = on ]; then rfkill unblock bluetooth 2>/dev/null; sleep 0.5; bc 8 power on >/dev/null
    else bc 8 power off >/dev/null; fi; echo ok ;;
  discoverable) bc 5 discoverable-timeout 180 >/dev/null; bc 5 discoverable "$2" >/dev/null; echo ok ;;
  scan) bc 14 --timeout 10 scan on >/dev/null; echo ok ;;
  pair)
    valid_mac "$2"
    out="$(bc 30 pair "$2")"
    case "$out" in *"Pairing successful"*|*AlreadyExists*) ;; *) answer false "Could not pair. Put the device in pairing mode and try again."; exit 1 ;; esac
    bc 5 trust "$2" >/dev/null
    out="$(bc 20 connect "$2")"
    case "$out" in *"Connection successful"*) answer true "Paired and connected" ;; *) answer true "Paired. Click Connect if it did not connect by itself." ;; esac ;;
  connect)
    valid_mac "$2"; out="$(bc 20 connect "$2")"
    case "$out" in *"Connection successful"*) answer true "Connected" ;; *) answer false "Could not connect. Is it switched on and near?" ;; esac ;;
  disconnect) valid_mac "$2"; bc 10 disconnect "$2" >/dev/null; answer true "Disconnected" ;;
  trust) valid_mac "$2"; if [ "$3" = on ]; then bc 5 trust "$2" >/dev/null; else bc 5 untrust "$2" >/dev/null; fi; echo ok ;;
  block) valid_mac "$2"; if [ "$3" = on ]; then bc 5 block "$2" >/dev/null; else bc 5 unblock "$2" >/dev/null; fi; echo ok ;;
  rename)
    valid_mac "$2"
    busctl --system set-property org.bluez "$(dev_path "$2")" org.bluez.Device1 Alias s "$3" >/dev/null 2>&1; echo ok ;;
  name) bc 5 system-alias "$2" >/dev/null; echo ok ;;
  forget) valid_mac "$2"; bc 10 remove "$2" >/dev/null; echo ok ;;
  *) echo "Usage: $0 state | power on|off | discoverable on|off | scan | pair|connect|disconnect|forget <mac> | trust|block <mac> on|off | rename <mac> <name> | name <name>"; exit 1 ;;
esac
