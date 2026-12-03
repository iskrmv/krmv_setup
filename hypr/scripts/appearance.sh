#!/bin/sh
# appearance.sh - the fonts and the mouse cursor (Settings > Appearance).
#   appearance.sh get                       what is set now (JSON)
#   appearance.sh cursors                   the installed cursor themes (JSON list)
#   appearance.sh fonts desktop|terminal    the installed font families (JSON list; the Settings window shows them in its own picker)
#   appearance.sh set <key> <value>         key: font | term_font | cursor | cursor_size
#   appearance.sh apply                     write the saved choices into every place that needs them (install.sh and login run this)
#   appearance.sh reset                     back to the defaults
# The choices live in ~/.local/state/krmv-setup/appearance.conf (key=value lines). Where they go:
#   desktop font:  the bar, panels and Settings (Quickshell reads the file; Settings tells it at once), rofi (theme/rofi/config.rasi),
#                  the lock screen (theme/hyprlock/hyprlock.conf)
#   terminal font: kitty (theme/kitty/kitty.conf; running kitty windows reload)
#   cursor:        Hyprland (hyprctl setcursor), GTK (gsettings + settings.ini), X11 / XWayland apps (~/.local/share/icons/default),
#                  and the next login (conf/env.lua reads the file)
# The editing is done on the installed copy in ~/.config/hypr, so re-running install.sh puts the defaults back and then runs
# "appearance.sh apply" to restore the saved choices.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CONF="$STATE/appearance.conf"
HYPR="${HYPR_CFG:-$HOME/.config/hypr}"
DEF_FONT="JetBrainsMono Nerd Font"
mkdir -p "$STATE"

cget() { v="$(sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
cput() { touch "$CONF"; if grep -q "^$1=" "$CONF"; then sed -i "s|^$1=.*|$1=$2|" "$CONF"; else echo "$1=$2" >> "$CONF"; fi; }
esc()  { printf '%s' "$1" | sed 's/[\\/&|]/\\&/g'; }              # safe inside a sed replacement that uses | as the separator

families() {         # families [mono]  -> one installed font family per line
  if [ "$1" = mono ]; then fc-list :spacing=100 family; else fc-list : family; fi | sed 's/,.*//; s/^ *//' | sort -fu
}
font_ok() { families | grep -Fxq "$1"; }

# ---------------------------------------------------------------------------------------------- apply
apply_desktop_font() {
  f="$(esc "$1")"
  [ -f "$HYPR/theme/rofi/config.rasi" ] && sed -i -E "s|(font: \")[^\"]*( (Bold )?[0-9]+\";)|\1$f\2|" "$HYPR/theme/rofi/config.rasi"
  [ -f "$HYPR/theme/hyprlock/hyprlock.conf" ] && sed -i -E "s|^( *font_family = ).*|\1$f|" "$HYPR/theme/hyprlock/hyprlock.conf"
  return 0
}
apply_term_font() {
  f="$(esc "$1")"
  [ -f "$HYPR/theme/kitty/kitty.conf" ] && sed -i -E "s|^(font_family +).*|\1$f|" "$HYPR/theme/kitty/kitty.conf"
  pkill -USR1 -x kitty 2>/dev/null          # running kitty windows load the new font
  return 0
}

set_ini() {          # set_ini <file> <key> <value>: change the line, or add it under [Settings]
  [ -f "$1" ] || return 0
  if grep -q "^$2=" "$1"; then sed -i --follow-symlinks "s|^$2=.*|$2=$3|" "$1"
  elif grep -q '^\[Settings\]' "$1"; then sed -i --follow-symlinks "/^\[Settings\]/a $2=$3" "$1"
  else printf '[Settings]\n%s=%s\n' "$2" "$3" >> "$1"; fi
}
apply_cursor() {
  t="$1"; s="$2"
  command -v hyprctl >/dev/null 2>&1 && hyprctl setcursor "$t" "$s" >/dev/null 2>&1
  if command -v gsettings >/dev/null 2>&1; then
    timeout 3 gsettings set org.gnome.desktop.interface cursor-theme "$t" >/dev/null 2>&1
    timeout 3 gsettings set org.gnome.desktop.interface cursor-size "$s" >/dev/null 2>&1
  fi
  for ini in "$HYPR/theme/gtk/settings3.ini" "$HYPR/theme/gtk/settings4.ini"; do
    set_ini "$ini" gtk-cursor-theme-name "$t"; set_ini "$ini" gtk-cursor-theme-size "$s"
  done
  d="$HOME/.local/share/icons/default"                 # X11 / XWayland / old apps read the cursor from here
  if [ "$t" = default ]; then rm -f "$d/index.theme"; else
    mkdir -p "$d"; printf '[Icon Theme]\nName=Default\nInherits=%s\n' "$t" > "$d/index.theme"
  fi
}
apply_all() {
  apply_desktop_font "$(cget font "$DEF_FONT")"
  apply_term_font "$(cget term_font "$DEF_FONT")"
  apply_cursor "$(cget cursor default)" "$(cget cursor_size 24)"
}

# ---------------------------------------------------------------------------------------------- lists
cursors_json() {
  {
    printf 'default\tSystem default\n'
    for d in /usr/share/icons/* "$HOME/.local/share/icons"/* "$HOME/.icons"/*; do
      [ -d "$d/cursors" ] || [ -d "$d/cursors_scalable" ] || continue
      id="$(basename "$d")"; [ "$id" = default ] && continue
      name="$(sed -n 's/^Name=//p' "$d/index.theme" 2>/dev/null | head -n1)"
      printf '%s\t%s\n' "$id" "${name:-$id}"
    done | sort -u -f -t "$(printf '\t')" -k1,1
  } | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {id: .[0], name: .[1]})'
}

fonts_json() {       # fonts_json desktop|terminal -> JSON list of installed families (emoji / icon-only fonts cannot show text, so they are left out)
  if [ "$1" = terminal ]; then list="$(families mono)"; else list="$(families)"; fi
  printf '%s\n' "$list" | grep -v '["<>&\\]' | grep -v -i 'emoji\|symbols' | jq -R -s -c 'split("\n") | map(select(length > 0))'
}

set_value() {        # set_value <key> <value>  -> checks it, saves it, applies it
  case "$1" in
    font|term_font)
      case "$2" in ''|*'"'*|*'\'*) return 1 ;; esac
      font_ok "$2" || return 1
      cput "$1" "$2"
      if [ "$1" = font ]; then apply_desktop_font "$2"; else apply_term_font "$2"; fi ;;
    cursor)
      case "$2" in ''|*/*|*' '*|*'"'*) return 1 ;; esac
      cursors_json | jq -r '.[].id' | grep -Fxq "$2" || return 1
      cput cursor "$2"; apply_cursor "$2" "$(cget cursor_size 24)" ;;
    cursor_size)
      case "$2" in 24|32|48|64) ;; *) return 1 ;; esac
      cput cursor_size "$2"; apply_cursor "$(cget cursor default)" "$2" ;;
    *) return 1 ;;
  esac
}

case "${1:-get}" in
  get)     jq -n -c --arg f "$(cget font "$DEF_FONT")" --arg t "$(cget term_font "$DEF_FONT")" \
             --arg c "$(cget cursor default)" --arg s "$(cget cursor_size 24)" \
             '{font: $f, termFont: $t, cursor: $c, cursorSize: ($s | tonumber)}' ;;
  cursors) cursors_json ;;
  fonts)   fonts_json "$2" ;;
  set)     set_value "$2" "$3" ;;
  apply)   apply_all ;;
  reset)   : > "$CONF"; apply_all ;;
  *) echo "Usage: $0 get | cursors | fonts desktop|terminal | set <font|term_font|cursor|cursor_size> <value> | apply | reset"; exit 1 ;;
esac
