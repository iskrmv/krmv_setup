#!/bin/sh
# battery.sh - does this computer have a battery? A laptop does, a desktop PC does not.
#   battery.sh present   exit status 0 when there is a real battery in the computer, 1 when there is none
#   battery.sh read      print the charge in percent, then the status (Charging, Discharging, Full ...)
#   battery.sh warn 20|10|5 [percent] [test]   show the low battery warning of that level (with "test" it is only shown, not remembered)
#   battery.sh warned    print the last level that was announced since the login (100 = none); "forget" clears it
# A wireless mouse or headset also shows up as a "battery" in the kernel; those have scope=Device and are ignored.
PS="${KRMV_PS:-/sys/class/power_supply}"

find_bat() {
  for b in "$PS"/*; do
    [ "$(cat "$b/type" 2>/dev/null)" = Battery ] || continue
    [ "$(cat "$b/scope" 2>/dev/null)" = Device ] && continue
    [ "$(cat "$b/present" 2>/dev/null)" = 0 ] && continue
    echo "$b"; return 0
  done
  return 1
}

STATE="${XDG_STATE_HOME:-$HOME/.local/state}/krmv-setup"
WARNED="${XDG_RUNTIME_DIR:-/tmp}/krmv-battery-warned"
warn() {
  pct="${2:-$1}"
  if [ "$3" != test ]; then
    echo "$1" > "$WARNED"
    [ -e "$STATE/battery-warn-off" ] && return 0
  fi
  # 20 % goes away by itself; 10 % and 5 % stay until they are closed or the charger is plugged in
  case "$1" in
    20) set -- normal   -1 battery-caution "Battery low"          "$pct% left. Plug in the charger soon." ;;
    10) set -- critical  0 battery-low     "Battery very low"     "$pct% left. Plug in the charger now." ;;
    5)  set -- critical  0 battery-empty   "Battery almost empty" "$pct% left. Save your work and plug in the charger." ;;
    *)  return 1 ;;
  esac
  notify-send -a Battery -u "$1" -t "$2" -i "$3" "$4" "$5"
}

case "${1:-present}" in
  present) find_bat >/dev/null ;;
  read)    b="$(find_bat)" || exit 1; cat "$b/capacity" "$b/status" ;;
  warn)    warn "$2" "$3" "$4" ;;
  warned)  cat "$WARNED" 2>/dev/null || echo 100 ;;
  forget)  rm -f "$WARNED" ;;
  *) echo "Usage: $0 present | read | warn 20|10|5 [percent] [test] | warned | forget"; exit 1 ;;
esac
