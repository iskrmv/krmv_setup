#!/bin/sh
# display-mode.sh - what the Fn "display" key does (the XF86Display key, also SUPER + P) and the buttons of Settings > Display > Screen mode.
# Like Windows + P:
#   internal   only the laptop screen          (the other screens are switched off)
#   mirror     duplicate: the same picture on every screen
#   extend     every screen shows its own part of the desktop
#   external   only the other screen(s)        (the laptop screen is switched off)
#   cycle      go to the next one: internal -> mirror -> extend -> external -> internal
#   status     print the mode that is on now
#   state      print "<mode> <number of screens>" (Settings reads this)
#   set <mode> go to that mode
# The laptop screen is the one called eDP-... / LVDS-... / DSI-...; on a desktop PC the first screen plays that part.
# The mode is applied at once and saved in monitors.tsv (with display.sh), which conf/display.lua reads at login. "Other screen only" is
# not used at login: started without that screen, the laptop screen would stay off. The resolution, scale, rotation and place you chose in
# Settings > Display are kept. A screen is never switched off unless another one stays on.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
mkdir -p "$STATE"
QUIET=""; [ "$2" = quiet ] || [ "$3" = quiet ] && QUIET=1          # called by Settings: no notification, the answer goes to stdout
note() { if [ -n "$QUIET" ]; then case "$1" in Could*|Only\ one*) echo "$1" ;; esac; else notify-send -t 3000 "Display" "$1" 2>/dev/null; fi; }

monitors_json() { hyprctl monitors all -j 2>/dev/null; }          # "all" also lists the screens that are switched off

# names: the laptop screen (or the first one), then the others
load() {
  json="$(monitors_json)"
  all="$(printf '%s' "$json" | jq -r '.[].name')"
  internal="$(printf '%s' "$json" | jq -r '[.[] | select(.name | test("^(eDP|LVDS|DSI)"))] | .[0].name // empty')"
  [ -n "$internal" ] || internal="$(printf '%s\n' "$all" | head -n1)"
  count="$(printf '%s\n' "$all" | grep -c .)"
}

detect() {            # sets MODE to the mode that is on now (internal, mirror, extend, external, or single when there is one screen)
  load
  MODE=single
  [ "$count" -ge 2 ] || return 0
  int_off="$(printf '%s' "$json" | jq -r --arg n "$internal" '.[] | select(.name == $n) | .disabled')"
  ext_on="$(printf '%s' "$json" | jq -r --arg n "$internal" '[.[] | select(.name != $n and .disabled == false)] | length')"
  mirrored="$(printf '%s' "$json" | jq -r --arg n "$internal" '[.[] | select(.name != $n and .disabled == false and (.mirrorOf != null and (.mirrorOf | tostring) != "none" and (.mirrorOf | tostring) != "" and (.mirrorOf | tostring) != "-1"))] | length')"
  if [ "$int_off" = true ]; then MODE=external
  elif [ "$ext_on" = 0 ]; then MODE=internal
  elif [ "$mirrored" != 0 ]; then MODE=mirror
  else MODE=extend; fi
}

go() {                # go <mode>: display.sh builds the layout from your saved screens (Settings > Display), applies and saves it
  load
  if [ "$count" -lt 2 ]; then note "Only one screen is connected. Connect a second screen first."; return 1; fi
  case "$1" in internal|mirror|extend|external) ;; *) echo "Usage: $0 internal|mirror|extend|external|cycle|status|state|set <mode>"; return 1 ;; esac
  out="$(sh "$(dirname "$0")/display.sh" mode "$1" 2>&1)" || { note "Could not change the screens. $out"; return 1; }
  case "$1" in
    internal) note "Only the laptop screen" ;;
    mirror)   note "Duplicate: the same picture on every screen" ;;
    extend)   note "Extend: every screen has its own part of the desktop" ;;
    external) note "Only the other screen" ;;
  esac
}

case "${1:-cycle}" in
  status) detect; echo "$MODE" ;;
  state)  detect; echo "$MODE $count" ;;
  cycle)
    detect
    case "$MODE" in
      internal) go mirror ;;
      mirror)   go extend ;;
      extend)   go external ;;
      external) go internal ;;
      *)        go internal ;;                       # a single screen: go() tells you to connect another
    esac ;;
  set) go "$2" ;;
  internal|mirror|extend|external) go "$1" ;;
  *) echo "Usage: $0 internal|mirror|extend|external|cycle|status|state|set <mode>"; exit 1 ;;
esac
