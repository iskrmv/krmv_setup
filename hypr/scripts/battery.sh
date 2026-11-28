#!/bin/sh
# battery.sh - does this computer have a battery? A laptop does, a desktop PC does not.
#   battery.sh present   exit status 0 when there is a real battery in the computer, 1 when there is none
#   battery.sh read      print the charge in percent, then the status (Charging, Discharging, Full ...)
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

case "${1:-present}" in
  present) find_bat >/dev/null ;;
  read)    b="$(find_bat)" || exit 1; cat "$b/capacity" "$b/status" ;;
  *) echo "Usage: $0 present | read"; exit 1 ;;
esac
