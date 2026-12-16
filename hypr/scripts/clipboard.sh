#!/bin/sh
# Clipboard history (cliphist + rofi). SUPER + V: the chosen entry becomes the current clipboard content.
#   clipboard.sh              pick from the history (rofi)
#   clipboard.sh start        start remembering (conf/autostart.lua; does nothing when the history is switched off)
#   clipboard.sh on|off       remember what you copy, or not (Settings > Privacy > Clipboard history); off also stops it at once
#   clipboard.sh clear        forget everything copied so far
#   clipboard.sh state        JSON: {"on":true,"count":12}
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
OFF="$STATE/clipboard-off"
mkdir -p "$STATE"

start() {
  [ -e "$OFF" ] && return 0
  pgrep -f "wl-paste --type text --watch cliphist store" >/dev/null 2>&1 || setsid wl-paste --type text --watch cliphist store >/dev/null 2>&1 < /dev/null &
  pgrep -f "wl-paste --type image --watch cliphist store" >/dev/null 2>&1 || setsid wl-paste --type image --watch cliphist store >/dev/null 2>&1 < /dev/null &
  return 0
}
stop() { pkill -f "wl-paste --type (text|image) --watch cliphist store" 2>/dev/null; return 0; }

case "${1:-pick}" in
  pick)
    if [ -e "$OFF" ]; then notify-send -i edit-paste "Clipboard" "Clipboard history is off (Settings > Privacy)." 2>/dev/null; exit 0; fi
    sel=$(cliphist list | rofi -dmenu -i -p "Clipboard" -display-columns 2) || exit 0
    [ -n "$sel" ] && printf '%s' "$sel" | cliphist decode | wl-copy ;;
  start) start ;;
  on)    rm -f "$OFF"; start ;;
  off)   : > "$OFF"; stop ;;
  clear) cliphist wipe 2>/dev/null; notify-send -i edit-clear "Clipboard" "Clipboard history cleared." 2>/dev/null ;;
  state)
    on=true; [ -e "$OFF" ] && on=false
    n="$(cliphist list 2>/dev/null | wc -l | tr -d ' ')"
    printf '{"on":%s,"count":%s}\n' "$on" "${n:-0}" ;;
  *) echo "Usage: $0 [pick|start|on|off|clear|state]"; exit 1 ;;
esac
