#!/bin/sh
# Plug sounds: a short sound when the charger or a USB device is plugged in / unplugged.
#   plug-sound.sh watch                          the background watcher (started at login by conf/autostart.lua)
#   plug-sound.sh play <power|usb> <plug|unplug> play one sound (respects the switches in Settings > Sound)
#   plug-sound.sh test <power|usb>               play "plug", then "unplug" in the chosen style, whatever the switches say
#   plug-sound.sh set <key> <value>              enabled|power|usb = 0|1, style = classic|device|soft|custom, volume = 20..100
#   plug-sound.sh json                           what the Settings app shows
# Styles: classic = the freedesktop power / device sounds, device = the device sound for both, soft = two quiet pops,
#         custom = your own files in ~/.local/state/krmv-setup/sounds/ named plug.<ext> and unplug.<ext> (ogg oga wav mp3 flac opus).
# Needs: sound-theme-freedesktop, paplay (libpulse) or pw-play (pipewire).
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CONF="$STATE/plug-sound.conf"
THEME="${KRMV_SOUND_THEME:-/usr/share/sounds/freedesktop/stereo}"
CUSTOM="$STATE/sounds"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
mkdir -p "$STATE"

cget() { v="$(sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
cput() { touch "$CONF"; if grep -q "^$1=" "$CONF"; then sed -i "s|^$1=.*|$1=$2|" "$CONF"; else echo "$1=$2" >> "$CONF"; fi; }

theme_file() {       # theme_file <name> -> path of the sound in the freedesktop theme (empty when it is missing)
  for e in oga ogg wav; do [ -r "$THEME/$1.$e" ] && { echo "$THEME/$1.$e"; return; }; done
}
custom_file() {      # custom_file plug|unplug
  for e in ogg oga wav mp3 flac opus; do [ -r "$CUSTOM/$1.$e" ] && { echo "$CUSTOM/$1.$e"; return; }; done
}

pick() {             # pick <power|usb> <plug|unplug> -> the sound file for the chosen style
  style="$(cget style classic)"
  if [ "$style" = custom ]; then
    f="$(custom_file "$2")"
    [ -n "$f" ] && { echo "$f"; return; }
    style=classic                                   # no custom file yet: the classic one
  fi
  case "$style:$1:$2" in
    classic:power:plug)   n=power-plug ;;
    classic:power:unplug) n=power-unplug ;;
    soft:*:plug)          n=message-new-instant ;;
    soft:*:unplug)        n=message ;;
    *:*:plug)             n=device-added ;;          # classic usb, and the "device" style for both
    *)                    n=device-removed ;;
  esac
  theme_file "$n"
}

play_file() {        # play_file <file>   (in the background; the volume is a percent)
  vol="$(cget volume 70)"
  if command -v paplay >/dev/null 2>&1; then
    paplay --volume="$((vol * 65536 / 100))" "$1" >/dev/null 2>&1 &
  elif command -v pw-play >/dev/null 2>&1; then
    pw-play --volume="$(awk -v v="$vol" 'BEGIN { printf "%.2f", v / 100 }')" "$1" >/dev/null 2>&1 &
  fi
}

play() {             # play <power|usb> <plug|unplug>
  [ "$(cget enabled 1)" = 1 ] || return 0
  [ "$(cget "$1" 1)" = 1 ] || return 0
  f="$(pick "$1" "$2")"
  [ -n "$f" ] && play_file "$f"
}

# is a charger (or a USB-C power source) connected right now? 1 or 0. A desktop PC has none: always 0.
ac_online() {
  for d in "${KRMV_PS:-/sys/class/power_supply}"/*; do
    [ -r "$d/type" ] || continue
    case "$(cat "$d/type" 2>/dev/null)" in Mains|USB*|Wireless) ;; *) continue ;; esac
    [ "$(cat "$d/online" 2>/dev/null)" = 1 ] && { echo 1; return; }
  done
  echo 0
}

watch() {
  exec 9>"$RUN/krmv-plug-watch.lock"
  flock -n 9 || exit 0
  devs="$RUN/krmv-plug-devs"; : > "$devs"
  last_ac="$(ac_online)"; last_play=0
  action=""; subsys=""; devtype=""; devpath=""
  udevadm monitor --udev --subsystem-match=power_supply --subsystem-match=usb --property 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      ACTION=*)    action="${line#ACTION=}" ;;
      SUBSYSTEM=*) subsys="${line#SUBSYSTEM=}" ;;
      DEVTYPE=*)   devtype="${line#DEVTYPE=}" ;;
      DEVPATH=*)   devpath="${line#DEVPATH=}" ;;
      "")
        now="$(date +%s%3N)"
        if [ "$subsys" = power_supply ]; then
          ac="$(ac_online)"
          if [ "$ac" != "$last_ac" ]; then
            last_ac="$ac"
            if [ "$ac" = 1 ]; then play power plug; else play power unplug; fi
          fi
        elif [ "$subsys" = usb ] && [ "$devtype" = usb_device ]; then
          if [ "$action" = add ]; then
            cls="$(cat "/sys$devpath/bDeviceClass" 2>/dev/null)"
            rem="$(cat "/sys$devpath/removable" 2>/dev/null)"
            # skip what is built into the computer (Bluetooth, camera...) and hubs, and never play twice within 0.7 s
            if [ "$rem" != fixed ] && [ "$cls" != e0 ] && [ "$cls" != 09 ] && [ $((now - last_play)) -gt 700 ]; then
              echo "$devpath" >> "$devs"; last_play="$now"; play usb plug
            fi
          elif [ "$action" = remove ] && grep -qxF "$devpath" "$devs" 2>/dev/null; then
            grep -vxF "$devpath" "$devs" > "$devs.tmp"; mv "$devs.tmp" "$devs"
            if [ $((now - last_play)) -gt 700 ]; then last_play="$now"; play usb unplug; fi
          fi
        fi
        action=""; subsys=""; devtype=""; devpath="" ;;
    esac
  done
}

json() {
  tj=false; [ -d "$THEME" ] && tj=true
  cj=false; [ -n "$(custom_file plug)" ] && [ -n "$(custom_file unplug)" ] && cj=true
  jq -n -c --arg en "$(cget enabled 1)" --arg pw "$(cget power 1)" --arg us "$(cget usb 1)" \
    --arg st "$(cget style classic)" --arg vo "$(cget volume 70)" --argjson th "$tj" --argjson cu "$cj" \
    '{enabled: ($en == "1"), power: ($pw == "1"), usb: ($us == "1"), style: $st, volume: ($vo | tonumber), themeOk: $th, customOk: $cu}'
}

case "${1:-json}" in
  watch) watch ;;
  play)  play "$2" "$3" ;;
  test)  case "$2" in power|usb) f="$(pick "$2" plug)"; [ -n "$f" ] && play_file "$f"; sleep 1.3
                                 f="$(pick "$2" unplug)"; [ -n "$f" ] && play_file "$f" ;; esac ;;
  set)
    case "$2:$3" in
      enabled:0|enabled:1|power:0|power:1|usb:0|usb:1) cput "$2" "$3" ;;
      style:classic|style:device|style:soft|style:custom) cput "$2" "$3" ;;
      volume:*) case "$3" in ''|*[!0-9]*) exit 1 ;; esac; [ "$3" -ge 20 ] && [ "$3" -le 100 ] && cput volume "$3" ;;
      *) exit 1 ;;
    esac ;;
  json)  json ;;
  *) echo "Usage: $0 watch | play <power|usb> <plug|unplug> | test <power|usb> | set <key> <value> | json"; exit 1 ;;
esac
