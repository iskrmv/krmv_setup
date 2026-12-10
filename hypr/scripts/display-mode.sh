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
# The mode is applied at once (hyprctl eval) and written to display-mode.tsv, which conf/display.lua reads at login (duplicate and
# "laptop screen only" are remembered; "other screen only" is not: started without that screen, the laptop screen would stay off). The resolution, scale
# and rotation you chose in Settings > Display (monitors.tsv) are kept. A screen is never switched off unless another one stays on.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
FILE="$STATE/monitors.tsv"
OUT="$STATE/display-mode.tsv"
mkdir -p "$STATE"
TAB="$(printf '\t')"
note() { notify-send -t 3000 "Display" "$1" 2>/dev/null; }

monitors_json() { hyprctl monitors all -j 2>/dev/null; }          # "all" also lists the screens that are switched off

# names: the laptop screen (or the first one), then the others
load() {
  json="$(monitors_json)"
  all="$(printf '%s' "$json" | jq -r '.[].name')"
  internal="$(printf '%s' "$json" | jq -r '[.[] | select(.name | test("^(eDP|LVDS|DSI)"))] | .[0].name // empty')"
  [ -n "$internal" ] || internal="$(printf '%s\n' "$all" | head -n1)"
  externals="$(printf '%s\n' "$all" | grep -vxF "$internal" | grep -v '^$')"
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

# one hl.monitor() call; the saved mode / scale / rotation of the screen are kept (monitors.tsv)
rule() {              # rule <name> <position> [mirror-of]
  awk -F'\t' -v n="$1" -v pos="$2" -v mir="$3" '
    BEGIN { m = "preferred"; s = "1"; t = 0 }
    $1 == n { m = $2; s = $4; t = $5 }
    END {
      if (s != "auto") s = s + 0
      printf "hl.monitor({ output = \"%s\", mode = \"%s\", position = \"%s\", scale = %s, transform = %d", n, m, pos, s, t
      if (mir != "") printf ", mirror = \"%s\"", mir
      printf " })\n"
    }' "$FILE" 2>/dev/null || printf 'hl.monitor({ output = "%s", mode = "preferred", position = "%s", scale = 1 })\n' "$1" "$2"
}
off_rule() { printf 'hl.monitor({ output = "%s", disabled = true })\n' "$1"; }

go() {                # go <mode>
  load
  if [ "$count" -lt 2 ]; then note "Only one screen is connected. Connect a second screen first."; return 1; fi
  lua=""; saved=""
  case "$1" in
    internal)
      lua="$(rule "$internal" 0x0)"
      for e in $externals; do lua="$lua
$(off_rule "$e")"; saved="$saved
off${TAB}$e"; done ;;
    mirror)
      lua="$(rule "$internal" 0x0)"
      for e in $externals; do lua="$lua
$(rule "$e" auto "$internal")"; saved="$saved
mirror${TAB}$e${TAB}$internal"; done ;;
    extend)
      lua="$(rule "$internal" 0x0)"
      for e in $externals; do lua="$lua
$(rule "$e" auto-right)"; done ;;
    external)
      first=1
      for e in $externals; do
        if [ "$first" = 1 ]; then lua="$lua
$(rule "$e" 0x0)"; first=0; else lua="$lua
$(rule "$e" auto-right)"; fi
      done
      lua="$lua
$(off_rule "$internal")"            # last: another screen is already on
      saved="" ;;                       # not saved for the next login: undocked, the laptop screen would be the one that is off
    *) echo "Usage: $0 internal|mirror|extend|external|cycle|status|state|set <mode>"; return 1 ;;
  esac
  out="$(timeout 8 hyprctl eval "$lua" 2>&1)"
  case "$out" in ok*|OK*|'') ;; *) note "Could not change the screens: $out"; return 1 ;; esac
  printf '%s\n' "$saved" | grep -v '^$' > "$OUT"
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
