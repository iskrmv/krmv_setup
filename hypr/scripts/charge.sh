#!/bin/sh
# charge.sh - Settings > System > Battery > Stop charging at. A battery that is not kept at 100 % all the time lives longer.
#   charge.sh state          {"supported":true|false,"limit":80}
#   charge.sh set 60|80|100  asks for the password; stays after a restart (/etc/tmpfiles.d/krmv-charge.conf)
# It works when the laptop's kernel driver offers charge_control_end_threshold (ThinkPad, ASUS, Dell, LG, Framework ...).
SYS="${KRMV_SYS:-/sys/class/power_supply}"
files() { for f in "$SYS"/BAT*/charge_control_end_threshold; do [ -e "$f" ] && echo "$f"; done; }

case "$1" in
  state)
    f="$(files | head -n1)"
    if [ -n "$f" ]; then
      v="$(cat "$f" 2>/dev/null)"; case "$v" in ''|0|*[!0-9]*) v=100 ;; esac
      printf '{"supported":true,"limit":%s}\n' "$v"
    else echo '{"supported":false,"limit":100}'; fi ;;
  set)
    case "$2" in 60|80|100) ;; *) exit 1 ;; esac
    [ -n "$(files)" ] || exit 1
    # The start value has to be lower than the end value, and some drivers refuse an end that is not above the present start.
    # shellcheck disable=SC2016
    pkexec sh -c '
      v="$1"; conf=/etc/tmpfiles.d/krmv-charge.conf; : > "$conf.new"
      for d in /sys/class/power_supply/BAT*; do
        [ -e "$d/charge_control_end_threshold" ] || continue
        if [ -e "$d/charge_control_start_threshold" ]; then
          echo 0 > "$d/charge_control_start_threshold"
          echo "w $d/charge_control_start_threshold - - - - 0" >> "$conf.new"
        fi 2>/dev/null
        echo "$v" > "$d/charge_control_end_threshold" || { rm -f "$conf.new"; exit 1; }
        echo "w $d/charge_control_end_threshold - - - - $v" >> "$conf.new"
      done
      if [ "$v" = 100 ]; then rm -f "$conf" "$conf.new"; else mv "$conf.new" "$conf"; fi' sh "$2" >/dev/null 2>&1
    code=$?
    [ "$code" = 0 ] || [ "$code" = 126 ] || notify-send "Battery" "The laptop did not accept this limit." 2>/dev/null
    exit "$code" ;;
  *) echo "Usage: $0 state | set 60|80|100"; exit 1 ;;
esac
