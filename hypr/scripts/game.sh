#!/bin/sh
# Game mode: Hyprland draws no animations, blur or shadows (conf/game.lua) and an animated wallpaper stands still.
# The bar does the rest: it hides notifications and asks for full power on the charger (theme/quickshell/shell.qml, "Game mode").
#   game.sh on | off | status        the shortcut is SUPER + SHIFT + G; it ends by itself when you log out
FLAG="${XDG_RUNTIME_DIR:-/tmp}/krmv-game"
case "$1" in
  on)     touch "$FLAG"; hyprctl eval 'krmv_game(true)' >/dev/null 2>&1; pkill -STOP -x mpvpaper 2>/dev/null ;;
  off)    rm -f "$FLAG"; hyprctl eval 'krmv_game(false)' >/dev/null 2>&1; pkill -CONT -x mpvpaper 2>/dev/null ;;
  status) [ -e "$FLAG" ] && echo on || echo off ;;
  *)      echo "Usage: $0 on | off | status"; exit 1 ;;
esac
exit 0
