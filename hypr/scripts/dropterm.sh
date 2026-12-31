#!/bin/sh
# The drop-down terminal: one key shows it at the top of the screen you are on, the same key hides it. What runs in it keeps running.
# It is your default terminal (Settings > Apps) on a special workspace; conf/rules.lua places it, conf/animations.lua moves it.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CLASS="krmv-drop"

win="$(hyprctl clients -j | jq -r --arg c "$CLASS" '[ .[] | select(.class == $c) ][0] // empty | "\(.address) \(.monitor) \(.size[0]) \(.size[1])"')"
if [ -z "$win" ]; then
  # a second press while the first one is still starting
  lock="${XDG_RUNTIME_DIR:-/tmp}/krmv-drop.lock"
  exec 9> "$lock"; flock -n 9 || exit 0
  term="$(sed -n 's/^TERMINAL=//p' "$STATE/apps.conf" 2>/dev/null | head -n1)"
  case "$(basename "${term:-kitty}")" in
    foot)      set -- foot --app-id="$CLASS" ;;
    alacritty) set -- alacritty --class "$CLASS" ;;
    wezterm)   set -- wezterm start --class "$CLASS" ;;
    *)         set -- kitty --class "$CLASS" ;;
  esac
  command -v "$1" >/dev/null 2>&1 || { notify-send "Drop-down terminal" "$1 is not installed"; exit 1; }
  "$@" >/dev/null 2>&1 9>&- &
  sleep 1
  exit 0
fi

# shellcheck disable=SC2086
set -- $win
addr="$1"; on="$2"; ww="$3"; wh="$4"
hyprctl dispatch 'hl.dsp.workspace.toggle_special("term")' >/dev/null

# moved to another screen, or the screen has another size now: fit it again (only when it was just shown)
hyprctl monitors -j | jq -r '.[] | select(.focused == true)
  | (if .transform % 2 == 1 then [.height, .width] else [.width, .height] end) as $s
  | "\(.id) \(.x) \(.y + .reserved[1]) \(($s[0] / .scale) | floor) \(($s[1] / .scale * 0.45) | floor) \(.specialWorkspace.name)"' | {
  read -r id x y w h shown
  [ "$shown" = "special:term" ] || exit 0
  [ "$id" = "$on" ] && [ "$w" = "$ww" ] && [ "$h" = "$wh" ] && exit 0
  hyprctl dispatch "hl.dsp.window.resize({ window = \"address:$addr\", x = $w, y = $h })" >/dev/null
  hyprctl dispatch "hl.dsp.window.move({ window = \"address:$addr\", x = $x, y = $y })" >/dev/null
}
