#!/bin/sh
# Backend of the Settings app (theme/quickshell/SettingsApp.qml). The app only draws; this script reads and changes things.
#   settings-api.sh state                 print everything the app shows, as one JSON object
#   settings-api.sh <action> [arguments]  do one thing (toggle-night, toggle-mouse, polkit, stretch, dns, display, geo,
#                                         location, phone, plug, layout, appearance, netmerge, wifi, audio, open); the app asks for the state again afterwards
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CFG="${HYPR_CFG:-$HOME/.config/hypr}"
S="$CFG/scripts"
mkdir -p "$STATE"

sget() { sed -n "s/^$1=//p" "$STATE/stretch.conf" 2>/dev/null | head -n1; }
sput() { touch "$STATE/stretch.conf"; if grep -q "^$1=" "$STATE/stretch.conf"; then sed -i "s|^$1=.*|$1=$2|" "$STATE/stretch.conf"; else echo "$1=$2" >> "$STATE/stretch.conf"; fi; }

state() {
  night=false; case "$(sh "$S/nightmode.sh" status 2>/dev/null)" in *[Oo][Nn]*|*true*|*active*) night=true ;; esac
  [ "$(sh "$S/mouse.sh" status 2>/dev/null)" = ON ] && mouse=true || mouse=false
  [ -e "$STATE/polkit-stock" ] && classic=true || classic=false
  [ -e "$STATE/battery-warn-off" ] && bwarn=false || bwarn=true
  pm_auto=false; [ "$(sh "$S/phone-mount.sh" status 2>/dev/null)" = on ] && pm_auto=true
  # never touch ~/Phone here (this runs every 4 s and would queue up with yazi on the slow phone connection)
  pm_mounted=false; [ "$(sh "$S/phone-mount.sh" mountednow 2>/dev/null)" = yes ] && pm_mounted=true
  pm_tool=false; command -v jmtpfs >/dev/null 2>&1 && pm_tool=true
  pm_dir="$(sh "$S/phone-mount.sh" dirnow 2>/dev/null)"; [ -n "$pm_dir" ] || pm_dir="$HOME/Phone"
  aget() { v="$(sed -n "s/^$1=//p" "$STATE/animations.conf" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
  anim="$(aget preset sharp)"; awin="$(aget window auto)"; aws="$(aget workspace auto)"
  [ "$(sget enabled)" = 1 ] && st_on=true || st_on=false
  sw="$(sget width)"; sh_="$(sget height)"; [ -n "$sw" ] || { sw=1440; sh_=1080; }
  st_method="$(sget method)"; [ -n "$st_method" ] || st_method=wayland
  iget() { v="$(sed -n "s/^$1=//p" "$STATE/input.conf" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
  input="$(jq -n -c --arg ms "$(iget mouse_sens 0)" --arg ma "$(iget mouse_accel adaptive)" --arg mn "$(iget mouse_natural false)" \
      --arg msc "$(iget mouse_scroll 1)" --arg lh "$(iget left_handed false)" --arg tn "$(iget tp_natural true)" \
      --arg tt "$(iget tp_tap true)" --arg td "$(iget tp_dwt true)" --arg ts "$(iget tp_scroll 0.5)" \
      '{mouseSens: ($ms | tonumber), mouseAccel: $ma, mouseNatural: ($mn == "true"), mouseScroll: ($msc | tonumber), leftHanded: ($lh == "true"),
        tpNatural: ($tn == "true"), tpTap: ($tt == "true"), tpDwt: ($td == "true"), tpScroll: ($ts | tonumber)}')"
  layouts="$(cat "$STATE/layouts" 2>/dev/null)"; [ -n "$layouts" ] || layouts="us,ru"

  monitors="$(hyprctl monitors -j 2>/dev/null | jq -c '[.[] | {name, make, model, width, height, x, y, transform,
      rate: (.refreshRate * 100 | round / 100), scale: (.scale * 100 | round / 100),
      modes: ([.availableModes[] | sub("Hz$"; "")] | reduce .[] as $m ([]; if index($m) then . else . + [$m] end))}]' 2>/dev/null)"
  [ -n "$monitors" ] || monitors='[]'

  geo="$(sh "$S/settings.sh" geo-list 2>/dev/null | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {app: .[0], allowed: (.[1] == "true")})' 2>/dev/null)"
  [ -n "$geo" ] || geo='[]'

  active="$(nmcli -t -f UUID connection show --active 2>/dev/null)"
  wifi="$(nmcli -t -f UUID,TYPE,AUTOCONNECT,AUTOCONNECT-PRIORITY,NAME connection show 2>/dev/null | while IFS=: read -r uuid type auto prio name; do
      case "$type" in *wireless*|*wifi*) ;; *) continue ;; esac
      name="$(printf '%s' "$name" | sed 's/\\:/:/g')"
      on=0; printf '%s\n' "$active" | grep -qx "$uuid" && on=1
      printf '%s\t%s\t%s\t%s\t%s\n' "$uuid" "$auto" "$prio" "$on" "$name"
    done | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {uuid: .[0], auto: (.[1] == "yes"), prio: (.[2] | tonumber? // 0), active: (.[3] == "1"), name: .[4]})' 2>/dev/null)"
  [ -n "$wifi" ] || wifi='[]'

  sinks="$(pactl --format=json list sinks 2>/dev/null | jq -c '[.[] | {name, desc: .description}]' 2>/dev/null)"
  [ -n "$sinks" ] || sinks='[]'
  defsink="$(pactl get-default-sink 2>/dev/null)"
  # DNS: read the drop-in file the `dns` command writes (instant); `dns status` is slow and was run on every refresh
  dns_on=false; dns_host=""
  if [ -r /etc/systemd/resolved.conf.d/90-dns-switch.conf ]; then
    dns_on=true
    dns_host="$(sed -n 's/^DNS=//p' /etc/systemd/resolved.conf.d/90-dns-switch.conf | head -n1 | tr ' ' '\n' | sed -n 's/^[^#]*#//p' | head -n1)"
    [ "$dns_host" = dns.adguard.com ] && dns_host=dns.adguard-dns.com
  fi
  # location service (GeoClue): on | off (masked) | missing
  loc=on
  case "$(systemctl is-enabled geoclue.service 2>&1)" in
    *masked*) loc=off ;;
    *"No such file"*|*"not-found"*|*"does not exist"*) loc=missing ;;
  esac
  plug="$(sh "$S/plug-sound.sh" json 2>/dev/null)"; [ -n "$plug" ] || plug='{"enabled":true,"power":true,"usb":true,"style":"classic","volume":70,"themeOk":true,"customOk":false}'
  appearance="$(sh "$S/appearance.sh" get 2>/dev/null)"; [ -n "$appearance" ] || appearance='{"font":"JetBrainsMono Nerd Font","termFont":"JetBrainsMono Nerd Font","cursor":"default","cursorSize":24}'
  nm_inst=false; command -v net-merge >/dev/null 2>&1 && nm_inst=true
  nm_run=false; pgrep -x net-merge >/dev/null 2>&1 && nm_run=true

  jq -n -c --argjson night "$night" --argjson mouse "$mouse" --argjson classic "$classic" --argjson bwarn "$bwarn" --arg anim "$anim" --arg awin "$awin" --arg aws "$aws" --argjson pmAuto "$pm_auto" --argjson pmMounted "$pm_mounted" --argjson pmTool "$pm_tool" --arg pmDir "$pm_dir" \
    --argjson stOn "$st_on" --arg stW "$sw" --arg stH "$sh_" --arg stM "$st_method" --argjson input "$input" --arg layouts "$layouts" \
    --argjson monitors "$monitors" --argjson geo "$geo" --argjson wifi "$wifi" \
    --argjson sinks "$sinks" --arg defsink "$defsink" --argjson dnsOn "$dns_on" --arg dnsHost "$dns_host" \
    --arg loc "$loc" --argjson appearance "$appearance" --argjson plug "$plug" --argjson nmInst "$nm_inst" --argjson nmRun "$nm_run" \
    '{night: $night, mouse: $mouse, polkitClassic: $classic, batteryWarn: $bwarn, animations: {preset: $anim, window: $awin, workspace: $aws}, phone: {auto: $pmAuto, mounted: $pmMounted, tool: $pmTool, dir: $pmDir},
      stretch: {enabled: $stOn, width: ($stW | tonumber), height: ($stH | tonumber), method: $stM}, layouts: $layouts,
      monitors: $monitors, input: $input, geo: $geo, wifi: $wifi, sinks: $sinks, defaultSink: $defsink, dnsOn: $dnsOn, dnsHost: $dnsHost,
      locState: $loc, appearance: $appearance, plug: $plug, netMerge: {installed: $nmInst, running: $nmRun}}'
}

case "${1:-state}" in
  state)         state ;;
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
  animations)    # animations preset <name> | window <style> | workspace <style>   (saved, then the config is reloaded)
    case "$2:$3" in
      preset:off|preset:sharp|preset:classic|preset:calm|preset:smooth|preset:playful) ;;
      window:auto|window:pop|window:slide|window:gnome|window:fade) ;;
      workspace:auto|workspace:slide|workspace:vertical|workspace:fade|workspace:slidefade) ;;
      *) exit 1 ;;
    esac
    touch "$STATE/animations.conf"
    if grep -q "^$2=" "$STATE/animations.conf"; then sed -i "s|^$2=.*|$2=$3|" "$STATE/animations.conf"; else echo "$2=$3" >> "$STATE/animations.conf"; fi
    hyprctl reload >/dev/null 2>&1
    # a reload resets live-only settings: bring the game mouse profile back
    sh "$S/mouse.sh" restore >/dev/null 2>&1 & ;;
  battery-warn)  # battery-warn toggle | test
    case "$2" in
      toggle) if [ -e "$STATE/battery-warn-off" ]; then rm -f "$STATE/battery-warn-off"; else : > "$STATE/battery-warn-off"; fi ;;
      test)   notify-send -u normal -i battery-caution "Battery low (test)" "This is how the 20% warning looks." ;;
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
  phone)         # phone toggle | mount | umount | diagnose   (mount and diagnose can take a while: they run in the background)
    case "$2" in
      toggle) sh "$S/phone-mount.sh" "$2" >/dev/null 2>&1 ;;
      mount|umount|diagnose) sh "$S/phone-mount.sh" "$2" >/dev/null 2>&1 & ;;
      setdir) sh "$S/phone-mount.sh" setdir "$3" >/dev/null 2>&1 & ;;                 # asks for the password once for /home/Phone
    esac ;;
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
  netmerge)      # netmerge start | stop   (the tray program of net-merge: it combines Wi-Fi + phone / Ethernet)
    command -v net-merge >/dev/null 2>&1 || exit 0
    case "$2" in
      start) if pgrep -x net-merge >/dev/null 2>&1; then net-merge on >/dev/null 2>&1; else setsid net-merge tray >/dev/null 2>&1 & fi ;;
      stop)  net-merge quit >/dev/null 2>&1 ;;
    esac ;;
  display)       sh "$S/display.sh" "$2" "$3" ;;
  geo)           sh "$S/settings.sh" geo-set "$2" "$3" ;;
  apps)          case "$2" in list) sh "$S/settings.sh" apps-json ;; set) sh "$S/settings.sh" app-set "$3" "$4" ;; esac ;;
  mime)          case "$2" in list) sh "$S/settings.sh" mimes-json ;; candidates) sh "$S/settings.sh" mime-candidates "$3" ;; set) sh "$S/settings.sh" mime-set "$3" "$4" ;; esac ;;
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
  wifi)          # wifi connect <uuid> | forget <uuid> | auto <uuid> yes|no
    case "$2" in
      scan)
        nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan yes 2>/dev/null | sed 's/\\:/\x01/g' \
          | jq -R -s -c 'split("\n") | map(select(length > 0) | split(":") | {inUse: (.[0] == "*"), signal: (.[1] | tonumber? // 0), secure: (.[2] != ""), ssid: (.[3:] | join(":") | gsub("\u0001"; ":"))})
                        | map(select(.ssid != "")) | group_by(.ssid) | map(max_by(.signal)) | sort_by(-.signal)' ;;
      join)    # wifi join <ssid> <password>   prints {"ok":true|false,"msg":"..."}
        ssid="$3"; pass="$4"
        saved=0; nmcli -t -f NAME connection show 2>/dev/null | grep -qxF "$ssid" && saved=1
        if [ "$saved" = 1 ]; then
          [ -n "$pass" ] && nmcli connection modify id "$ssid" wifi-sec.psk "$pass" >/dev/null 2>&1
          out="$(nmcli connection up id "$ssid" 2>&1)"; rc=$?
        elif [ -n "$pass" ]; then
          out="$(nmcli device wifi connect "$ssid" password "$pass" 2>&1)"; rc=$?
        else
          out="$(nmcli device wifi connect "$ssid" 2>&1)"; rc=$?
        fi
        if [ "$rc" = 0 ]; then
          nmcli connection modify id "$ssid" connection.autoconnect yes >/dev/null 2>&1
          jq -n -c '{ok: true, msg: "Connected"}'
        else
          # a profile that was just created with a wrong password must not stay behind
          [ "$saved" = 0 ] && nmcli connection delete id "$ssid" >/dev/null 2>&1
          case "$out" in
            *[Ss]ecrets*|*"(7)"*|*"(4)"*|*assword*|*handshake*|*authentication*) msg="Wrong password. Try again." ;;
            *"No network with SSID"*|*"not found"*) msg="That network is not in range right now." ;;
            *) msg="Could not connect: $(printf '%s' "$out" | head -n1)" ;;
          esac
          jq -n -c --arg msg "$msg" '{ok: false, msg: $msg}'
        fi ;;
      connect) nmcli connection up uuid "$3" >/dev/null 2>&1 || notify-send "Wi-Fi" "Could not connect. Is the password still right?" ;;
      forget)  nmcli connection delete uuid "$3" >/dev/null 2>&1 || pkexec nmcli connection delete uuid "$3" ;;
      auto)    nmcli connection modify uuid "$3" connection.autoconnect "$4" >/dev/null 2>&1 || pkexec nmcli connection modify uuid "$3" connection.autoconnect "$4" ;;
    esac ;;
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
      phone)      sh "$S/run-in-terminal.sh" yazi "$(sh "$S/phone-mount.sh" dirnow)" ;;
      cleanup)    sh "$S/run-in-terminal.sh" bash -c "sh $S/cleanup.sh; echo; read -r -p 'Press Enter to close ' _" ;;
      plug-sounds) mkdir -p "$STATE/sounds"; sh "$S/run-in-terminal.sh" yazi "$STATE/sounds" ;;
      netmerge)   sh "$S/run-in-terminal.sh" bash -c "net-merge list; echo; net-merge status; echo; read -r -p 'Press Enter to close ' _" ;;
    esac ;;
  *) echo "Usage: $0 state | toggle-night | toggle-mouse | polkit | stretch | dns | display | geo | location | phone | plug | appearance | netmerge | wifi | audio | open"; exit 1 ;;
esac
