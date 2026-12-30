#!/bin/sh
# Installed as /usr/local/bin/rofi (it calls the real /usr/bin/rofi).
# Why: rofi on Wayland scrolls the opposite way from every other app when a touchpad uses natural scrolling,
# and rofi cannot tell a touchpad from a mouse. So while a rofi window is open the touchpad uses normal
# scrolling (a regular mouse is never affected) and the touchpad goes back to YOUR setting when rofi closes
# (Settings > Input > Touchpad > Natural scrolling, saved in input.conf). If you keep natural scrolling off, nothing is touched at all.
# It also opens rofi on the screen you are using (the focused monitor), unless a -monitor is given.
REAL=/usr/bin/rofi
[ -x "$REAL" ] || REAL="$(command -v -p rofi 2>/dev/null)"
case " $* " in
  *" -dump-"*|*" -help "*|*" -h "*|*" -v "*|*" -version "*|*" -e "*|*" -list-"*) exec "$REAL" "$@" ;;
esac
flag="${XDG_RUNTIME_DIR:-/tmp}/krmv-rofi-scroll"
# left behind by a rofi that was killed: without this the touchpad would keep the wrong direction until the next restart
[ -d "$flag" ] && ! kill -0 "$(cat "$flag/pid" 2>/dev/null)" 2>/dev/null && rm -rf "$flag"
conf="${KRMV_STATE:-$HOME/.local/state/krmv-setup}/input.conf"
saved() { v="$(sed -n 's/^tp_natural=//p' "$conf" 2>/dev/null | head -n1)"; [ "$v" = false ] && echo false || echo true; }   # default: true
owner=0
if [ "$(saved)" = true ] && command -v hyprctl >/dev/null 2>&1 && mkdir "$flag" 2>/dev/null; then
  owner=1; echo $$ > "$flag/pid"
  hyprctl eval 'hl.config({ input = { touchpad = { natural_scroll = false } } })' >/dev/null 2>&1
fi
restore() {
  if [ "$owner" = 1 ]; then
    hyprctl eval "hl.config({ input = { touchpad = { natural_scroll = $(saved) } } })" >/dev/null 2>&1
    rm -rf "$flag"
    owner=0
  fi
}
trap 'restore' EXIT HUP INT TERM
# the focused screen (Hyprland), by name: rofi on Wayland picks the output with that name
mon=""
case " $* " in
  *" -monitor "*) ;;
  *) command -v hyprctl >/dev/null 2>&1 && mon="$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .name' 2>/dev/null | head -n1)" ;;
esac
# a plain list (emoji, clipboard, shortcuts ...) has no icons: do not keep an empty column for them
case " $* " in *" -dmenu "*) set -- "$@" -theme-str 'element { children: [ element-text ]; }' ;; esac
if [ -n "$mon" ]; then "$REAL" -monitor "$mon" "$@"; else "$REAL" "$@"; fi
rc=$?
restore
exit $rc
