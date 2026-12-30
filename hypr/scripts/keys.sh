#!/bin/sh
# Shows every shortcut in a rofi list (SUPER + /). Edit hypr/data/shortcuts.txt to change the list.
list="$HOME/.config/hypr/data/shortcuts.txt"
[ -f "$list" ] || { notify-send "Shortcuts" "Missing $list"; exit 1; }
rofi -dmenu -i -no-custom -p "Shortcuts" \
  -theme-str 'window { width: 760px; } listview { lines: 11; }' < "$list" >/dev/null
