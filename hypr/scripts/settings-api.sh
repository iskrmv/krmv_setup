#!/bin/sh
# Backend of the Settings app (theme/quickshell/SettingsApp.qml). The app only draws; this script reads and changes things.
#   settings-api.sh state [page]          print what the app shows (for that page only; everything without a page), as one JSON object
#   settings-api.sh <action> [arguments]  do one thing (toggle-night, toggle-mouse, polkit, stretch, dns, display, geo,
#                                         location, phone, usb, plug, layout, displaymode, appearance, netmerge, wifi, audio, open); the app asks for the state again afterwards
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CFG="${HYPR_CFG:-$HOME/.config/hypr}"
S="$CFG/scripts"
mkdir -p "$STATE"

sget() { sed -n "s/^$1=//p" "$STATE/stretch.conf" 2>/dev/null | head -n1; }
sput() { touch "$STATE/stretch.conf"; if grep -q "^$1=" "$STATE/stretch.conf"; then sed -i "s|^$1=.*|$1=$2|" "$STATE/stretch.conf"; else echo "$1=$2" >> "$STATE/stretch.conf"; fi; }

# Reads a key=value file ONCE into variables (prefix + key): no sed / grep process per key.
loadconf() {         # loadconf <file> <prefix>
  [ -r "$1" ] || return 0
  # shellcheck disable=SC2034
  while IFS='=' read -r k v; do                      # (v is used by the eval below)
    case "$k" in ''|*[!a-z_]*) continue ;; esac
    eval "$2$k=\$v"
  done < "$1"
}

# state [page]: what the Settings app shows. The app asks every few seconds, and only for the page that is open (0 Display,
# 1 Appearance, 2 Network, 3 Sound, 4 Input, 6 Privacy, 9 System; the other pages have nothing to poll). Without a page everything is
# returned. Asking for everything every time started about a hundred programs per refresh, which made the window stutter.
state() {
  page="${1:-all}"
  out='{}'
  add()  { out="$(printf '%s' "$out" | jq -c --argjson p "$1" '. + $p')"; }
  want() { [ "$page" = all ] || [ "$page" = "$1" ]; }

  if want 0; then                                                      # ---- Display
    night=false; case "$(sh "$S/nightmode.sh" status 2>/dev/null)" in *[Oo][Nn]*|*true*|*active*) night=true ;; esac
    sc_enabled=; sc_width=; sc_height=; sc_method=; loadconf "$STATE/stretch.conf" sc_
    [ "$sc_enabled" = 1 ] && st_on=true || st_on=false
    sw="$sc_width"; sh_="$sc_height"; [ -n "$sw" ] || { sw=1440; sh_=1080; }
    st_method="${sc_method:-wayland}"
    monitors="$(sh "$S/display.sh" json 2>/dev/null)"                     # every screen, also the ones that are off
    [ -n "$monitors" ] || monitors='[]'
    dm="$(sh "$S/display-mode.sh" state 2>/dev/null)"; screen_mode="${dm%% *}"; screens="${dm#* }"      # "<mode> <number of screens>"
    case "$screens" in ''|*[!0-9]*) screens=1 ;; esac
    add "$(jq -n -c --argjson night "$night" --argjson stOn "$st_on" --arg stW "$sw" --arg stH "$sh_" --arg stM "$st_method" --argjson monitors "$monitors" \
      --arg sm "${screen_mode:-single}" --argjson scr "$screens" \
      '{night: $night, monitors: $monitors, screenMode: $sm, screens: $scr, stretch: {enabled: $stOn, width: ($stW | tonumber), height: ($stH | tonumber), method: $stM}}')"
  fi

  if want 1; then                                                      # ---- Appearance
    appearance="$(sh "$S/appearance.sh" get 2>/dev/null)"; [ -n "$appearance" ] || appearance='{"font":"JetBrainsMono Nerd Font","termFont":"JetBrainsMono Nerd Font","cursor":"default","cursorSize":24}'
    add "$(jq -n -c --argjson a "$appearance" '{appearance: $a}')"
    an_preset=; an_speed=; an_window=; an_workspace=; an_popup=; an_blink=; an_trail=; an_glide=; loadconf "$STATE/animations.conf" an_
    add "$(jq -n -c --arg p "${an_preset:-sharp}" --arg s "${an_speed:-normal}" --arg w "${an_window:-auto}" --arg ws "${an_workspace:-auto}" --arg pop "${an_popup:-grow}" \
      --arg bl "${an_blink:-smooth}" --arg tr "${an_trail:-short}" --arg gl "${an_glide:-on}" \
      '{animations: {preset: $p, speed: $s, window: $w, workspace: $ws, popup: $pop, blink: $bl, trail: $tr, glide: $gl}}')"
  fi

  if want 2; then                                                      # ---- Network
    # the Wi-Fi list itself is loaded by the page with `wifi list` (wifi.sh), not every few seconds here
    wifi_radio=false; [ "$(timeout 5 nmcli radio wifi 2>/dev/null)" = enabled ] && wifi_radio=true
    # DNS: read the drop-in file the `dns` command writes (instant); `dns status` is slow
    dns_on=false; dns_host=""
    if [ -r /etc/systemd/resolved.conf.d/90-dns-switch.conf ]; then
      dns_on=true
      dns_host="$(sed -n 's/^DNS=//p' /etc/systemd/resolved.conf.d/90-dns-switch.conf | head -n1 | tr ' ' '\n' | sed -n 's/^[^#]*#//p' | head -n1)"
      [ "$dns_host" = dns.adguard.com ] && dns_host=dns.adguard-dns.com
    fi
    netmerge="$(sh "$S/netmerge.sh" state 2>/dev/null)"; [ -n "$netmerge" ] || netmerge='{"installed":false}'
    airplane=false; [ "$(sh "$S/wifi.sh" airplane state 2>/dev/null)" = on ] && airplane=true
    vpns="$(sh "$S/vpn.sh" list 2>/dev/null)"; [ -n "$vpns" ] || vpns='[]'
    hot="$(sh "$S/hotspot.sh" state 2>/dev/null)"; [ -n "$hot" ] || hot='{"possible":false,"on":false,"name":"","password":""}'
    add "$(jq -n -c --argjson a "$airplane" --argjson v "$vpns" --argjson h "$hot" '{airplane: $a, vpns: $v, hotspot: $h}')"
    add "$(jq -n -c --argjson wifiRadio "$wifi_radio" --argjson dnsOn "$dns_on" --arg dnsHost "$dns_host" --argjson nm "$netmerge" \
      '{wifiRadio: $wifiRadio, dnsOn: $dnsOn, dnsHost: $dnsHost, netMerge: $nm}')"
  fi

  if want 3; then                                                      # ---- Sound
    sinks="$(pactl --format=json list sinks 2>/dev/null | jq -c '[.[] | {name, desc: .description}]' 2>/dev/null)"; [ -n "$sinks" ] || sinks='[]'
    defsink="$(pactl get-default-sink 2>/dev/null)"
    plug="$(sh "$S/plug-sound.sh" json 2>/dev/null)"; [ -n "$plug" ] || plug='{"enabled":true,"power":true,"usb":true,"style":"classic","volume":70,"themeOk":true,"customOk":false}'
    sound="$(sh "$S/sound.sh" state 2>/dev/null)"; [ -n "$sound" ] || sound='{"outputs":[],"inputs":[],"cards":[],"apps":[]}'
    add "$(jq -n -c --argjson sinks "$sinks" --arg defsink "$defsink" --argjson plug "$plug" --argjson sound "$sound" '{sinks: $sinks, defaultSink: $defsink, plug: $plug, sound: $sound}')"
  fi

  if want 4; then                                                      # ---- Input
    [ "$(sh "$S/mouse.sh" status 2>/dev/null)" = ON ] && mouse=true || mouse=false
    in_mouse_sens=; in_mouse_accel=; in_mouse_natural=; in_mouse_scroll=; in_left_handed=; in_tp_natural=; in_tp_tap=; in_tp_dwt=; in_tp_scroll=
    loadconf "$STATE/input.conf" in_
    input="$(jq -n -c --arg ms "${in_mouse_sens:-0}" --arg ma "${in_mouse_accel:-adaptive}" --arg mn "${in_mouse_natural:-false}" \
        --arg msc "${in_mouse_scroll:-1}" --arg lh "${in_left_handed:-false}" --arg tn "${in_tp_natural:-true}" \
        --arg tt "${in_tp_tap:-true}" --arg td "${in_tp_dwt:-true}" --arg ts "${in_tp_scroll:-0.5}" \
        '{mouseSens: ($ms | tonumber), mouseAccel: $ma, mouseNatural: ($mn == "true"), mouseScroll: ($msc | tonumber), leftHanded: ($lh == "true"),
          tpNatural: ($tn == "true"), tpTap: ($tt == "true"), tpDwt: ($td == "true"), tpScroll: ($ts | tonumber)}')"
    layouts="$(cat "$STATE/layouts" 2>/dev/null)"; [ -n "$layouts" ] || layouts="us,ru"
    add "$(jq -n -c --argjson mouse "$mouse" --argjson input "$input" --arg layouts "$layouts" '{mouse: $mouse, input: $input, layouts: $layouts}')"
  fi

  if want 6; then                                                      # ---- Privacy
    geo="$(sh "$S/settings.sh" geo-list 2>/dev/null | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {app: .[0], allowed: (.[1] == "true")})' 2>/dev/null)"
    [ -n "$geo" ] || geo='[]'
    loc=on                                                             # location service (GeoClue): on | off (masked) | missing
    case "$(systemctl is-enabled geoclue.service 2>&1)" in
      *masked*) loc=off ;;
      *"No such file"*|*"not-found"*|*"does not exist"*) loc=missing ;;
    esac
    clip="$(sh "$S/clipboard.sh" state 2>/dev/null)"; [ -n "$clip" ] || clip='{"on":true,"count":0}'
    add "$(jq -n -c --argjson geo "$geo" --arg loc "$loc" --argjson clip "$clip" '{geo: $geo, locState: $loc, clipboard: $clip}')"
  fi

  if want 9; then                                                      # ---- System
    [ -e "$STATE/polkit-stock" ] && classic=true || classic=false
    [ -e "$STATE/battery-warn-off" ] && bwarn=false || bwarn=true
    add "$(jq -n -c --argjson classic "$classic" --argjson bwarn "$bwarn" '{polkitClassic: $classic, batteryWarn: $bwarn}')"
    power="$(sh "$S/power.sh" get 2>/dev/null)"; [ -n "$power" ] || power='{"screen":0,"lock":0,"sleep":0}'
    add "$(jq -n -c --argjson p "$power" '{power: $p}')"
    hud=true; [ "$(sh "$S/game.sh" hud status 2>/dev/null)" = off ] && hud=false
    charge="$(sh "$S/charge.sh" state 2>/dev/null)"; [ -n "$charge" ] || charge='{"supported":false,"limit":100}'
    last="$(sh "$S/updates.sh" last 2>/dev/null)"; [ -n "$last" ] || last='{"date":"","count":0}'
    add "$(jq -n -c --argjson h "$hud" --argjson c "$charge" --argjson l "$last" '{hud: $h, charge: $c, lastUpdate: $l}')"
  fi

  if want 10; then                                                     # ---- Devices (phone + USB drives)
    ps="$(sh "$S/phone-mount.sh" state 2>/dev/null)"                    # one call: <auto on|off> <mounted yes|no> <folder>
    pm_auto=false; [ "${ps%% *}" = on ] && pm_auto=true
    rest="${ps#* }"; pm_mounted=false; [ "${rest%% *}" = yes ] && pm_mounted=true
    pm_dir="${rest#* }"; [ -n "$pm_dir" ] && [ "$pm_dir" != "$rest" ] || pm_dir=/home/Phone
    pm_tool=false; command -v jmtpfs >/dev/null 2>&1 && pm_tool=true
    phones="$(sh "$S/phone-mount.sh" list 2>/dev/null)"; [ -n "$phones" ] || phones='[]'
    usb="$(sh "$S/usb-mount.sh" state 2>/dev/null)"; [ -n "$usb" ] || usb='{"auto":false,"dir":"system","helper":false,"drives":[]}'
    add "$(jq -n -c --argjson pmAuto "$pm_auto" --argjson pmMounted "$pm_mounted" --argjson pmTool "$pm_tool" --arg pmDir "$pm_dir" --argjson usb "$usb" --argjson phones "$phones" \
      '{phone: {auto: $pmAuto, mounted: $pmMounted, tool: $pmTool, dir: $pmDir, list: $phones}, usb: $usb}')"
    bt="$(sh "$S/bt.sh" state 2>/dev/null)"; [ -n "$bt" ] || bt='{"present":false,"powered":false,"discoverable":false,"name":"","devices":[]}'
    add "$(jq -n -c --argjson bt "$bt" '{bt: $bt}')"
  fi

  if want 11; then                                                     # ---- Notifications
    nt="$(sh "$S/notify.sh" get 2>/dev/null)"; [ -n "$nt" ] || nt='{"dnd":false,"seconds":10,"position":"top-right","sound":false,"muted":[],"apps":[]}'
    add "$(jq -n -c --argjson n "$nt" '{notify: $n}')"
  fi

  printf '%s\n' "$out"
}

case "${1:-state}" in
  state)         state "$2" ;;
  input)         # input set <key> <value>
    [ "$2" = set ] || exit 1
    key="$3"; val="$4"
    case "$val" in true|false|adaptive|flat) ;; ''|*[!0-9.-]*) exit 1 ;; esac
    case "$key" in
      mouse_sens)    lua="sensitivity = $val" ;;
      mouse_accel)   lua="accel_profile = \"$val\"" ;;
      mouse_natural) lua="natural_scroll = $val" ;;
      mouse_scroll)  lua="scroll_factor = $val" ;;
      left_handed)   lua="left_handed = $val" ;;
      tp_natural)    lua="touchpad = { natural_scroll = $val }" ;;
      tp_tap)        lua="touchpad = { tap_to_click = $val }" ;;
      tp_dwt)        lua="touchpad = { disable_while_typing = $val }" ;;
      tp_scroll)     lua="touchpad = { scroll_factor = $val }" ;;
      *) exit 1 ;;
    esac
    touch "$STATE/input.conf"
    if grep -q "^$key=" "$STATE/input.conf"; then sed -i "s|^$key=.*|$key=$val|" "$STATE/input.conf"; else echo "$key=$val" >> "$STATE/input.conf"; fi
    hyprctl eval "hl.config({ input = { $lua } })" >/dev/null 2>&1 ;;
  animations)    # animations preset|speed|window|workspace|popup|blink|trail|glide <value>   (saved, then the config is reloaded)
    case "$2:$3" in
      preset:off|preset:snappy|preset:sharp|preset:classic|preset:calm|preset:smooth|preset:fluid|preset:spring|preset:playful) ;;
      speed:slow|speed:normal|speed:fast) ;;
      popup:grow|popup:zoom|popup:slide|popup:fade|popup:none) ;;
      blink:off|blink:blink|blink:smooth|trail:off|trail:short|trail:long|glide:on|glide:off) ;;
      window:auto|window:pop|window:zoom|window:slide|window:rise|window:drop|window:gnome|window:fade) ;;
      workspace:auto|workspace:slide|workspace:vertical|workspace:fade|workspace:slidefade|workspace:vertfade) ;;
      *) exit 1 ;;
    esac
    touch "$STATE/animations.conf"
    if grep -q "^$2=" "$STATE/animations.conf"; then sed -i "s|^$2=.*|$2=$3|" "$STATE/animations.conf"; else echo "$2=$3" >> "$STATE/animations.conf"; fi
    case "$2" in
      popup) exit 0 ;;                                                 # only the shell's own popups: nothing to tell Hyprland
      blink|trail|glide) sh "$S/appearance.sh" term_motion; exit 0 ;;  # only the terminal
      preset) sh "$S/appearance.sh" term_motion ;;
    esac
    hyprctl reload >/dev/null 2>&1
    # a reload resets live-only settings: bring the game mouse profile back
    sh "$S/mouse.sh" restore >/dev/null 2>&1 & ;;
  battery-warn)  # battery-warn toggle | test
    case "$2" in
      toggle) if [ -e "$STATE/battery-warn-off" ]; then rm -f "$STATE/battery-warn-off"; else : > "$STATE/battery-warn-off"; fi ;;
      test)   # the three warnings, one after the other, exactly as the real ones look (20 %, 10 %, 5 %)
        ( for l in 20 10 5; do sh "$S/battery.sh" warn "$l" "$l" test; sleep 3; done ) >/dev/null 2>&1 & ;;
    esac ;;
  toggle-night)  sh "$S/nightmode.sh" toggle >/dev/null 2>&1 ;;
  toggle-mouse)  sh "$S/mouse.sh" toggle >/dev/null 2>&1 ;;
  polkit)        # polkit themed|classic
    SHELL_QML="$CFG/theme/quickshell/shell.qml"
    if [ "$2" = classic ]; then : > "$STATE/polkit-stock"; qs -p "$SHELL_QML" ipc call polkit classic >/dev/null 2>&1
    else rm -f "$STATE/polkit-stock"; qs -p "$SHELL_QML" ipc call polkit themed >/dev/null 2>&1; fi ;;
  stretch)       # stretch enabled 0|1   |   stretch size 1440x1080   |   stretch copy
    case "$2" in
      enabled) sput enabled "$3"; [ -n "$(sget width)" ] || { sput width 1440; sput height 1080; } ;;
      method)  sput method "$3" ;;
      size)    sput width "${3%x*}"; sput height "${3#*x}" ;;
      copy)    printf '%s' 'krmv-stretch %command%' | wl-copy 2>/dev/null; notify-send "Stretch" "Copied: krmv-stretch %command%  (paste it into the game's Steam Launch Options)" 2>/dev/null ;;
    esac ;;
  dns)           # dns <host> | stop     prints {"ok":true|false,"msg":"...","warn":"..."}   (can take up to ~30 s)
    case "$2" in
      stop) out="$(dns stop 2>&1 </dev/null)"; rc=$? ;;
      *)    out="$(dns "$2" 2>&1 </dev/null)"; rc=$? ;;
    esac
    if [ "$rc" = 0 ]; then
      if [ "$2" = stop ]; then msg="Back to your network's own DNS."; else msg="Now using $2."; fi
      warn=""
      case "$out" in *"DNS query: failed"*|*"HTTPS: failed"*) warn="Set, but a test lookup failed. Port 853 may be blocked on this network: turn it off if the internet is gone." ;; esac
      jq -n -c --arg msg "$msg" --arg warn "$warn" '{ok: true, msg: $msg, warn: $warn}'
    else
      case "$rc" in
        126|127) msg="Cancelled." ;;
        *) msg="$(printf '%s\n' "$out" | sed -n 's/^Error: //p' | head -n1)"
           [ -n "$msg" ] || msg="$(printf '%s\n' "$out" | grep -v '^$' | tail -n1)"
           [ -n "$msg" ] || msg="It did not work (exit code $rc)." ;;
      esac
      jq -n -c --arg msg "$msg" '{ok: false, msg: $msg}'
    fi ;;
  phone)         # phone toggle | mount | umount [folder] | diagnose   (mount and diagnose can take a while: they run in the background)
    case "$2" in
      toggle) sh "$S/phone-mount.sh" "$2" >/dev/null 2>&1 ;;
      mount|diagnose) sh "$S/phone-mount.sh" "$2" >/dev/null 2>&1 & ;;
      umount) sh "$S/phone-mount.sh" umount "$3" >/dev/null 2>&1 & ;;
      setdir) sh "$S/phone-mount.sh" setdir "$3" >/dev/null 2>&1 & ;;                 # asks for the password once for /home/Phone
    esac ;;
  usb)           # usb mount <dev|all> | umount <dev|folder|all> | auto on|off | setdir system|home   (scripts/usb-mount.sh)
    case "$2" in
      mount|umount) sh "$S/usb-mount.sh" "$2" "${3:-all}" >/dev/null 2>&1 ;;
      auto|setdir)  sh "$S/usb-mount.sh" "$2" "$3" >/dev/null 2>&1 ;;
    esac ;;
  displaymode)   # displaymode internal|mirror|extend|external|cycle   (see display-mode.sh; the Fn display key does "cycle")
    sh "$S/display-mode.sh" "$2" quiet 2>&1 ;;                     # prints why it did not work, or nothing
  layout)        # layout available | add <layout> | remove <layout> | next   (see layout.sh)
    sh "$S/layout.sh" "$2" "$3" ;;
  appearance)    # appearance get | cursors | pick desktop|terminal | set <key> <value> | reset   (see appearance.sh)
    sh "$S/appearance.sh" "$2" "$3" "$4" ;;
  plug)          # plug set <key> <value> | test power|usb
    case "$2" in
      set)  sh "$S/plug-sound.sh" set "$3" "$4" ;;
      test) sh "$S/plug-sound.sh" test "$3" >/dev/null 2>&1 & ;;
    esac ;;
  location)      # location on | off   (the whole location service, for every app: GeoClue is masked or unmasked)
    case "$2" in
      off) pkexec sh -c 'systemctl stop geoclue.service 2>/dev/null; systemctl mask geoclue.service' >/dev/null 2>&1 \
             || notify-send "Location" "Could not switch the location service off." 2>/dev/null ;;
      on)  pkexec systemctl unmask geoclue.service >/dev/null 2>&1 \
             && { a=/usr/lib/geoclue-2.0/demos/agent; pgrep -f "$a" >/dev/null 2>&1 || { [ -x "$a" ] && setsid "$a" >/dev/null 2>&1 & }; } \
             || notify-send "Location" "Could not switch the location service on." 2>/dev/null ;;
    esac ;;
  netmerge)      # netmerge start | stop | update | autostart on|off   (scripts/netmerge.sh: Wi-Fi + phone / Ethernet together)
    shift; sh "$S/netmerge.sh" "$@" ;;
  display)       sh "$S/display.sh" "$2" "$3" "$4" ;;                    # json | apply <lines> | keep | revert | reset | forget <screen> <mode>
  geo)           sh "$S/settings.sh" geo-set "$2" "$3" ;;
  apps)          case "$2" in list) sh "$S/settings.sh" apps-json ;; set) sh "$S/settings.sh" app-set "$3" "$4" ;; types) sh "$S/settings.sh" role-types "$3" ;;
                   use) sh "$S/settings.sh" use-app "$3" ;; reset) sh "$S/settings.sh" apps-reset ;; esac ;;
  mime)          case "$2" in find) sh "$S/settings.sh" mime-find "$3" ;; candidates) sh "$S/settings.sh" mime-candidates "$3" ;; set) sh "$S/settings.sh" mime-set "$3" "$4" ;; esac ;;
  binds)         case "$2" in list) sh "$S/settings.sh" binds-json ;; fixed) sh "$S/settings.sh" binds-fixed ;; set) sh "$S/settings.sh" bind-set "$3" "$4" ;; reset) sh "$S/settings.sh" binds-reset ;; esac ;;
  camera)        # camera state | block | unblock | portal <app> yes|no
    case "$2" in
      state)
        blocked=false; [ -e /etc/modprobe.d/krmv-camera-block.conf ] && blocked=true
        present=false; ls /dev/video* >/dev/null 2>&1 && present=true
        [ "$blocked" = true ] && present=true
        inuse="$(find /proc/[0-9]*/fd -lname '/dev/video*' 2>/dev/null | sed 's|/proc/\([0-9]*\)/.*|\1|' | sort -u \
                 | while read -r pid; do cat "/proc/$pid/comm" 2>/dev/null; done | sort -u | jq -R -s -c 'split("\n") | map(select(length > 0))')"
        [ -n "$inuse" ] || inuse='[]'
        portal="$(command -v flatpak >/dev/null 2>&1 && flatpak permissions devices camera 2>/dev/null \
                 | awk '$1 == "devices" && $2 == "camera" { print $3 "\t" $4 }' \
                 | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {app: .[0], allowed: (.[1] == "yes")})')"
        [ -n "$portal" ] || portal='[]'
        jq -n -c --argjson present "$present" --argjson blocked "$blocked" --argjson inuse "$inuse" --argjson portal "$portal" \
          '{present: $present, blocked: $blocked, inUse: $inuse, portal: $portal}' ;;
      block)   pkexec sh -c 'printf "install uvcvideo /bin/false\n" > /etc/modprobe.d/krmv-camera-block.conf; modprobe -r uvcvideo' \
                 || notify-send "Camera" "Could not switch the camera off (is an app using it?)" ;;
      unblock) pkexec sh -c 'rm -f /etc/modprobe.d/krmv-camera-block.conf; modprobe uvcvideo' ;;
      portal)  flatpak permission-set devices camera "$3" "$4" ;;
    esac ;;
  wifi)          # wifi list [scan] | join <ssid> [password] | down|forget <uuid> | auto <uuid> yes|no | power on|off   (scripts/wifi.sh)
    shift; sh "$S/wifi.sh" "$@" ;;
  hotspot)       shift; sh "$S/hotspot.sh" "$@" ;;                        # on | off | set <name> <password>
  hud)           sh "$S/game.sh" hud "$2" ;;                               # on | off   (FPS in games)
  charge)        sh "$S/charge.sh" set "$2" ;;                             # 60 | 80 | 100
  power)         shift; sh "$S/power.sh" "$@" ;;                         # set screen|lock|sleep <seconds>
  airplane)      sh "$S/wifi.sh" airplane "$2" ;;                         # on | off
  backup)        shift; sh "$S/backup.sh" "$@" ;;                         # export | files | import <file>
  android)       # android state | files | add <file> | remove <package> | setup   (see scripts/android.sh)
    if [ "$2" = setup ]; then setsid sh "$S/run-in-terminal.sh" sh "$S/android.sh" setup >/dev/null 2>&1 &
    else shift; sh "$S/android.sh" "$@"; fi ;;
  vpn)           shift; sh "$S/vpn.sh" "$@" ;;                            # list | up|down|delete <uuid> | files | import <file>
  bt)            shift; sh "$S/bt.sh" "$@" ;;                             # see scripts/bt.sh
  clipboard)     sh "$S/clipboard.sh" "$2" >/dev/null 2>&1 ;;             # on | off | clear
  sound)         shift; sh "$S/sound.sh" "$@" ;;                          # see scripts/sound.sh
  notify)        shift; sh "$S/notify.sh" "$@" ;;                         # set <key> <value> | mute|unmute <app> | test
  audio)         # audio boost | diagnostics | sink <name>
    case "$2" in
      boost) sh "$S/audio.sh" boost ;;
      diagnostics) sh "$S/audio.sh" diagnostics ;;
      sink)  pactl set-default-sink "$3" ;;
    esac ;;
  open)          # open apps | shortcuts | wifi-new | layouts | cleanup
    case "$2" in
      apps)       sh "$S/settings.sh" apps ;;
      shortcuts)  sh "$S/settings.sh" shortcuts ;;
      wifi-new)   sh "$S/network.sh" connect ;;
      layouts)    sh "$S/layout.sh" ;;
      welcome)    qs -p "$CFG/theme/quickshell/shell.qml" ipc call welcome open >/dev/null 2>&1 ;;
      phone-share) qs -p "$CFG/theme/quickshell/shell.qml" ipc call phone open >/dev/null 2>&1 ;;
      phone)      d="$3"; [ -n "$d" ] || d="$(sh "$S/phone-mount.sh" dirnow)"; sh "$S/run-in-terminal.sh" yazi "$d" ;;
      usb)        case "$3" in /home/Usb*|"$HOME"/Usb*) sh "$S/run-in-terminal.sh" yazi "$3" ;; esac ;;
      cleanup)    sh "$S/run-in-terminal.sh" bash -c "sh $S/cleanup.sh; echo; read -r -p 'Press Enter to close ' _" ;;
      plug-sounds) mkdir -p "$STATE/sounds"; sh "$S/run-in-terminal.sh" yazi "$STATE/sounds" ;;
      netmerge)   sh "$S/run-in-terminal.sh" bash -c "net-merge list; echo; net-merge status; echo; read -r -p 'Press Enter to close ' _" ;;
    esac ;;
  *) echo "Usage: $0 state | toggle-night | toggle-mouse | polkit | stretch | dns | display | geo | location | phone | usb | plug | appearance | netmerge | wifi | airplane | vpn | bt | clipboard | sound | notify | power | audio | open"; exit 1 ;;
esac
