#!/bin/sh
# Game mode: Hyprland draws no animations, blur or shadows (conf/game.lua) and an animated wallpaper stands still.
# The bar does the rest: it hides notifications and asks for full power on the charger (theme/quickshell/shell.qml, "Game mode").
#   game.sh on | off | status        the shortcut is SUPER + SHIFT + G; it ends by itself when you log out
#   game.sh hud on | off | status    show FPS and temperatures in games while game mode is on (MangoHud)
# MangoHud is loaded by every Vulkan game (also Windows games in Steam), see conf/env.lua, and reads its own config file, which is written
# here: hidden normally, visible in game mode. It notices the change while the game is running.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
HUD="$STATE/mangohud.conf"
FLAG="${XDG_RUNTIME_DIR:-/tmp}/krmv-game"
hud() {              # hud show | hide
  [ -e "$STATE/hud-off" ] && set -- hide
  {
    echo "# written by scripts/game.sh"
    [ "$1" = show ] || echo no_display
    # the desktop's own programs that use Vulkan
    echo "blacklist=mpv,quickshell,qs,Hyprland,satty,chrome,chromium,brave,firefox,code,electron,obs"
    printf '%s\n' legacy_layout=0 position=top-left fps fps_color_change=0 frametime=0 gpu_stats gpu_temp cpu_stats cpu_temp ram \
      font_size=20 round_corners=0 background_alpha=0.55 background_color=1A1B26 text_color=C0CAF5 \
      gpu_color=0DB9D7 cpu_color=0DB9D7 ram_color=0DB9D7 engine_color=AD8EE6 table_columns=3 toggle_hud=Shift_R+F12
  } > "$HUD.new"
  # written into the same file: MangoHud watches it
  cat "$HUD.new" > "$HUD"; rm -f "$HUD.new"
}
mkdir -p "$STATE"
case "$1" in
  hud)
    case "$2" in
      on)  rm -f "$STATE/hud-off"
           hyprctl eval "hl.env('MANGOHUD', '1'); hl.env('MANGOHUD_CONFIGFILE', '$HUD')" >/dev/null 2>&1 ;;       # for the games that are started from now on
      off) : > "$STATE/hud-off" ;;
      status) [ -e "$STATE/hud-off" ] && echo off || echo on; exit 0 ;;
      *) exit 1 ;;
    esac
    if [ -e "$FLAG" ]; then hud show; else hud hide; fi ;;
  on)     touch "$FLAG"; hud show; hyprctl eval 'krmv_game(true)' >/dev/null 2>&1; pkill -STOP -x mpvpaper 2>/dev/null ;;
  off)    rm -f "$FLAG"; hud hide; hyprctl eval 'krmv_game(false)' >/dev/null 2>&1; pkill -CONT -x mpvpaper 2>/dev/null ;;
  status) [ -e "$FLAG" ] && echo on || echo off ;;
  *)      echo "Usage: $0 on | off | status | hud on|off|status"; exit 1 ;;
esac
exit 0
