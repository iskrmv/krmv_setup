#!/bin/sh
# power.sh - when the screen turns off, locks and the computer sleeps (Settings > System > Power). Default: NEVER, all three.
#   power.sh get                       JSON: {"screen":0,"lock":0,"sleep":0}  (seconds, 0 = never)
#   power.sh set screen|lock|sleep <seconds>
#   power.sh apply                     writes ~/.config/hypr/hypridle.conf from the saved choice and restarts hypridle
# hypridle does the waiting. A playing video (or a game) holds the screen on by itself, as browsers and mpv ask for that.
# Closing the lid still sleeps (and locks first): that is logind, not this file. Hibernation is not used anywhere.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CONF="$STATE/power.conf"
OUT="${KRMV_HYPRIDLE:-$HOME/.config/hypr/hypridle.conf}"
mkdir -p "$STATE"

val() { v="$(sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n1)"; case "$v" in ''|*[!0-9]*) echo 0 ;; *) echo "$v" ;; esac; }

write_conf() {
  s="$(val screen)"; l="$(val lock)"; z="$(val sleep)"
  on='hyprctl dispatch '"'"'hl.dsp.dpms({ action = "enable" })'"'"''
  off='hyprctl dispatch '"'"'hl.dsp.dpms({ action = "disable" })'"'"''
  {
    echo "# ~/.config/hypr/hypridle.conf - WRITTEN BY scripts/power.sh from Settings > System > Power (changes here are overwritten)."
    echo "general {"
    echo "    lock_cmd = pidof hyprlock || hyprlock      # what \"loginctl lock-session\" runs"
    echo "    before_sleep_cmd = loginctl lock-session   # lock BEFORE sleep (closing the lid sleeps, so it locks too)"
    echo "    after_sleep_cmd = $on"
    echo "}"
    if [ "$s" -gt 0 ]; then
      # a short dim first, so you can move the mouse before the screen goes dark
      if [ "$s" -gt 30 ]; then
        printf '\nlistener {\n    timeout = %s\n    on-timeout = brightnessctl -s set 10%%\n    on-resume = brightnessctl -r\n}\n' "$((s - 20))"
      fi
      printf '\nlistener {\n    timeout = %s\n    on-timeout = %s\n    on-resume = %s && brightnessctl -r\n}\n' "$s" "$off" "$on"
    fi
    if [ "$l" -gt 0 ]; then printf '\nlistener {\n    timeout = %s\n    on-timeout = loginctl lock-session\n}\n' "$l"; fi
    if [ "$z" -gt 0 ]; then printf '\nlistener {\n    timeout = %s\n    on-timeout = systemctl suspend\n}\n' "$z"; fi
  } > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"
}

restart() {
  pkill -x hypridle 2>/dev/null
  [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hypridle >/dev/null 2>&1 && { setsid hypridle >/dev/null 2>&1 < /dev/null & }
  return 0
}

case "${1:-get}" in
  get)   printf '{"screen":%s,"lock":%s,"sleep":%s}\n' "$(val screen)" "$(val lock)" "$(val sleep)" ;;
  set)
    case "$2" in screen|lock|sleep) ;; *) echo "Usage: $0 set screen|lock|sleep <seconds>"; exit 1 ;; esac
    case "$3" in ''|*[!0-9]*) echo "seconds: a number (0 = never)"; exit 1 ;; esac
    touch "$CONF"; grep -v "^$2=" "$CONF" > "$CONF.tmp"; echo "$2=$3" >> "$CONF.tmp"; mv "$CONF.tmp" "$CONF"
    write_conf; restart ;;
  apply) write_conf; restart ;;
  *) echo "Usage: $0 get | set screen|lock|sleep <seconds> | apply"; exit 1 ;;
esac
