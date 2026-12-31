#!/bin/sh
# appearance.sh - the fonts and the mouse cursor (Settings > Appearance).
#   appearance.sh get                       what is set now (JSON)
#   appearance.sh cursors                   the installed cursor themes (JSON list)
#   appearance.sh fonts desktop|terminal    the installed font families (JSON list; the Settings window shows them in its own picker)
#   appearance.sh set <key> <value>         key: font | term_font | cursor | cursor_size | palette | accent | transparency | glass | blur
#   appearance.sh term_motion               the terminal's cursor and scrolling, from animations.conf (Settings > Appearance > Animations)
#   appearance.sh apply                     write the saved choices into every place that needs them (install.sh and login run this)
#   appearance.sh reset [fonts|colors]      back to the defaults (only the fonts, only the colours and glass, or everything)
# Colours and glass (Quickshell: bar, panels, popups, Settings, notifications):
#   palette       tokyo-night (default) | catppuccin | nord | gruvbox | dracula | rose-pine | everforest
#   accent        #rrggbb, the colour of the icons and highlights; "default" = the palette's own
#   transparency  on | off     how see-through the windows are (off = solid)
#   glass         subtle | light | medium   how much (alpha 0.92 / 0.85 / 0.75)
#   blur          on | off     blur of what is behind the windows (Hyprland layer rule krmv-quickshell-blur in conf/rules.lua;
#                              it only shows when transparency is on). Switched live with `hyprctl eval`, else at the next login.
# The choices live in ~/.local/state/krmv-setup/appearance.conf (key=value lines). Where they go:
#   desktop font:  the bar, panels and Settings (Quickshell reads the file; Settings tells it at once), rofi (theme/rofi/config.rasi),
#                  the lock screen (theme/hyprlock/hyprlock.conf)
#   colours:       the same Quickshell windows, and rofi (the values come from theme/quickshell/Palettes.qml)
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
apply_colors() {     # the colours of the chosen scheme and accent -> rofi
  qml="$HYPR/theme/quickshell/Palettes.qml"; rasi="$HYPR/theme/rofi/config.rasi"
  [ -f "$qml" ] && [ -f "$rasi" ] || return 0
  p="$(sed -n "/\"$(cget palette tokyo-night)\":/,/}/p" "$qml" | tr '\n' ' ')"
  c() { printf '%s' "$p" | sed -n "s/.*[ {]$1: \"\(#[0-9a-fA-F]\{6\}\)\".*/\1/p"; }
  bg="$(c bg)"; fg="$(c fg)"; [ -n "$bg" ] && [ -n "$fg" ] || return 0
  mix() { echo $(( (0x$(printf '%s' "$bg" | cut -c"$1") * 92 + 0x$(printf '%s' "$fg" | cut -c"$1") * 8) / 100 )); }      # the box and the selected row: a little lighter
  alt="$(printf '#%02x%02x%02x' "$(mix 2-3)" "$(mix 4-5)" "$(mix 6-7)")"
  [ "$(cget palette tokyo-night)" = tokyo-night ] && alt="#1f2335"
  ac="$(cget accent "")"; [ -n "$ac" ] || ac="$(c icon)"
  for kv in "bg $bg" "bg-alt $alt" "fg $fg" "muted $(c muted)" "dim $(c dim)" "bright $(c bright)" "accent $ac" "urgent $(c red)"; do
    sed -i -E "s|^( +${kv%% *}: +)#[0-9a-fA-F]{6};|\1${kv#* };|" "$rasi"
  done
}
apply_term_font() {
  f="$(esc "$1")"
  [ -f "$HYPR/theme/kitty/kitty.conf" ] && sed -i -E "s|^(font_family +).*|\1$f|" "$HYPR/theme/kitty/kitty.conf"
  pkill -USR1 -x kitty 2>/dev/null          # running kitty windows load the new font
  return 0
}

apply_term_motion() {        # the cursor blinks softly and glides to where it jumps; a touchpad scroll runs out slowly. All off with the preset "off".
  k="$HYPR/theme/kitty/kitty.conf"; [ -f "$k" ] || return 0
  aget() { v="$(sed -n "s/^$1=//p" "$STATE/animations.conf" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
  blink="$(aget blink smooth)"; trail="$(aget trail short)"; glide="$(aget glide on)"
  [ "$(aget preset sharp)" = off ] && { blink=off; trail=off; glide=off; }
  case "$blink" in off) blink=0 ;; blink) blink=0.6 ;; *) blink="0.6 ease-in-out" ;; esac
  case "$trail" in off) trail=0; decay="0.06 0.18" ;; long) trail=1; decay="0.1 0.4" ;; *) trail=1; decay="0.06 0.18" ;; esac
  case "$glide" in off) glide=0 ;; *) glide=0.96 ;; esac
  for kv in "cursor_blink_interval $blink" "cursor_trail $trail" "cursor_trail_decay $decay" "momentum_scroll $glide"; do
    sed -i -E "s|^(${kv%% *} +).*|\\1${kv#* }|" "$k"
  done
  pkill -USR1 -x kitty 2>/dev/null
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
apply_blur() {       # apply_blur on|off: the rule is made in conf/rules.lua (a global handle); switch it live, or reload the config as a fallback
  command -v hyprctl >/dev/null 2>&1 || return 0
  if [ "$1" = on ]; then v=true; else v=false; fi
  out="$(hyprctl eval "if krmv_blur then krmv_blur:set_enabled($v) else error('no handle') end" 2>&1)"
  case "$out" in ok*|OK*|'') ;; *) hyprctl reload >/dev/null 2>&1 ;; esac
}
apply_all() {
  apply_desktop_font "$(cget font "$DEF_FONT")"
  apply_term_font "$(cget term_font "$DEF_FONT")"
  apply_term_motion
  apply_colors
  apply_cursor "$(cget cursor default)" "$(cget cursor_size 24)"
  apply_blur "$(cget blur on)"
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
    palette)
      case "$2" in tokyo-night|catppuccin|nord|gruvbox|dracula|rose-pine|everforest) cput palette "$2"; apply_colors ;; *) return 1 ;; esac ;;
    accent)
      case "$2" in
        default) sed -i '/^accent=/d' "$CONF" 2>/dev/null; apply_colors; return 0 ;;
        '#'[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]) cput accent "$2"; apply_colors ;;
        *) return 1 ;;
      esac ;;
    transparency) case "$2" in on|off) cput transparency "$2" ;; *) return 1 ;; esac ;;
    glass)        case "$2" in subtle|light|medium) cput glass "$2" ;; *) return 1 ;; esac ;;
    blur)         case "$2" in on|off) cput blur "$2"; apply_blur "$2" ;; *) return 1 ;; esac ;;
    *) return 1 ;;
  esac
}

case "${1:-get}" in
  term_motion) apply_term_motion ;;
  get)     jq -n -c --arg f "$(cget font "$DEF_FONT")" --arg t "$(cget term_font "$DEF_FONT")" \
             --arg c "$(cget cursor default)" --arg s "$(cget cursor_size 24)" \
             --arg pa "$(cget palette tokyo-night)" --arg ac "$(cget accent "")" --arg tr "$(cget transparency on)" \
             --arg gl "$(cget glass subtle)" --arg bl "$(cget blur on)" \
             '{font: $f, termFont: $t, cursor: $c, cursorSize: ($s | tonumber), palette: $pa, accent: $ac,
               transparency: ($tr == "on"), glass: $gl, blur: ($bl == "on")}' ;;
  cursors) cursors_json ;;
  fonts)   fonts_json "$2" ;;
  set)     set_value "$2" "$3" ;;
  apply)   apply_all ;;
  reset)   case "$2" in
             fonts)  sed -i '/^font=/d; /^term_font=/d' "$CONF" 2>/dev/null ;;
             colors) sed -i '/^palette=/d; /^accent=/d; /^transparency=/d; /^glass=/d; /^blur=/d' "$CONF" 2>/dev/null ;;
             *)      : > "$CONF" ;;
           esac
           apply_all ;;
  *) echo "Usage: $0 get | cursors | fonts desktop|terminal | set <font|term_font|cursor|cursor_size> <value> | apply | reset [fonts|colors]"; exit 1 ;;
esac
