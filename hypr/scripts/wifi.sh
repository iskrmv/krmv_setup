#!/bin/sh
# wifi.sh - one Wi-Fi backend for Settings > Network and the bar's Wi-Fi panel (NetworkManager / nmcli).
#
#   wifi.sh list [scan]         JSON: the networks nearby (and saved ones that are not nearby), best first.
#                               "scan" asks the Wi-Fi card for a fresh scan first (takes a few seconds).
#   wifi.sh join <ssid> [pass]  connect (switching from the current network is one step: no "disconnect" first)
#                               prints {"ok":true|false,"msg":"...","needPassword":true|false}
#   wifi.sh down <uuid>         disconnect
#   wifi.sh forget <uuid>       delete a saved network
#   wifi.sh auto <uuid> yes|no  connect by itself or not
#   wifi.sh power on|off        Wi-Fi radio
#   wifi.sh radio               prints on / off
#   wifi.sh qr <ssid>           JSON: {"ok":..,"msg":"..","password":"..","rows":["## #..", ...]} for the QR code of a saved network
#   wifi.sh qr --hotspot        the same for the hotspot (hotspot.sh)
#   wifi.sh airplane on|off|state   airplane mode: Wi-Fi, mobile data and Bluetooth off; off again = back to how they were
#   wifi.sh diagnose            writes wifi-diagnose.txt (Wi-Fi card, driver, what happened before the last freeze)
#
# No password window ever: install.sh adds a polkit rule that lets you change Wi-Fi / VPN settings, and the Wi-Fi password is only
# ever typed in the bar's panel or in Settings (a wrong one shows a message there, never a separate dialog).
# Every nmcli call has a time limit, so nothing here can hang Settings or the bar. A new "join" stops an older one
# that is still waiting (click network A, then B: B wins).
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
mkdir -p "$STATE"
PIDF="$STATE/wifi-join.pid"
WAIT="${KRMV_WIFI_WAIT:-25}"                 # seconds NetworkManager may take to connect

nm() { timeout 10 nmcli "$@" 2>/dev/null; }

# saved Wi-Fi profiles: uuid <TAB> autoconnect <TAB> name   (nmcli writes a colon inside a name as \:)
saved() {
  nm -t -f UUID,TYPE,AUTOCONNECT,NAME connection show | awk -F: '
    $2 ~ /wireless|wifi/ { name = $4; for (i = 5; i <= NF; i++) name = name ":" $i; gsub(/\\:/, ":", name); if (name != "krmv-hotspot") printf "%s\t%s\t%s\n", $1, $3, name }'
}
uuid_of() { saved | awk -F'\t' -v s="$1" '$3 == s { print $1; exit }'; }

list() {
  if [ "$1" = scan ]; then timeout 8 nmcli device wifi rescan >/dev/null 2>&1; sleep 2; fi
  active="$(nm -t -f UUID,TYPE connection show --active | awk -F: '$2 ~ /wireless|wifi/ { print $1 }')"
  nearby="$(nm -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no | sed 's/\\:/\x01/g')"
  printf '%s\n' "$nearby" | jq -R -s -c --arg saved "$(saved)" --arg active "$active" '
    ($saved | split("\n") | map(select(length > 0) | split("\t") | { uuid: .[0], auto: (.[1] == "yes"), name: .[2] })) as $sv
    | ($active | split("\n")) as $act
    | (split("\n") | map(select(length > 0) | split(":")
         | { inUse: (.[0] == "*"), signal: (.[1] | tonumber? // 0), secure: ((.[2] // "") != "" and .[2] != "--"),
             ssid: (.[3:] | join(":") | gsub("\u0001"; ":")) })
       | map(select(.ssid != "")) | group_by(.ssid) | map(max_by(.signal))) as $near
    | ($near | map(. as $n | ([ $sv[] | select(.name == $n.ssid) ][0]) as $s
         | $n + { saved: ($s != null), uuid: ($s.uuid // ""), auto: ($s.auto // false),
                  active: ($n.inUse or (($s.uuid // "") as $u | $u != "" and ($act | index($u)) != null)) }))
      + ($sv | map(select(.name as $nm | ($near | map(.ssid) | index($nm)) == null))
             | map({ ssid: .name, signal: -1, secure: true, inUse: false, saved: true, uuid: .uuid, auto: .auto,
                     active: (.uuid as $u | ($act | index($u)) != null) }))
    | sort_by([ (if .active then 0 else 1 end), (if .signal < 0 then 1 else 0 end), -.signal, .ssid ])' 2>/dev/null || echo '[]'
}

answer() { jq -n -c --argjson ok "$1" --arg msg "$2" --argjson need "${3:-false}" '{ok: $ok, msg: $msg, needPassword: $need}'; }

join() {
  ssid="$1"; pass="$2"
  [ -n "$ssid" ] || { answer false "No network name."; return 1; }
  # a click on another network while the first one is still connecting: stop the first one
  if [ -s "$PIDF" ]; then
    old="$(cat "$PIDF")"
    [ "$old" != "$$" ] && { pkill -P "$old" 2>/dev/null; kill "$old" 2>/dev/null; }
  fi
  echo "$$" > "$PIDF"
  nm radio wifi on >/dev/null
  uuid="$(uuid_of "$ssid")"
  created=0
  if [ -n "$uuid" ]; then
    [ -n "$pass" ] && nm connection modify uuid "$uuid" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$pass" >/dev/null
    out="$(timeout $((WAIT + 10)) nmcli --wait "$WAIT" connection up uuid "$uuid" 2>&1)"; rc=$?
  else
    created=1
    if [ -n "$pass" ]; then out="$(timeout $((WAIT + 10)) nmcli --wait "$WAIT" device wifi connect "$ssid" password "$pass" 2>&1)"; rc=$?
    else out="$(timeout $((WAIT + 10)) nmcli --wait "$WAIT" device wifi connect "$ssid" 2>&1)"; rc=$?; fi
  fi
  [ "$(cat "$PIDF" 2>/dev/null)" = "$$" ] && rm -f "$PIDF"
  if [ "$rc" = 0 ]; then
    u="$(uuid_of "$ssid")"; [ -n "$u" ] && nm connection modify uuid "$u" connection.autoconnect yes >/dev/null
    answer true "Connected to $ssid"; return 0
  fi
  # what went wrong, in plain words; a profile made just now with a wrong password must not stay behind
  newu="$(uuid_of "$ssid")"
  case "$out" in
    *[Ss]ecrets*|*"(7)"*|*assword*|*handshake*|*4-way*|*authenticat*|*psk*|*"key-mgmt"*)
      [ "$created" = 1 ] && [ -n "$newu" ] && nm connection delete uuid "$newu" >/dev/null
      if [ -n "$pass" ] || [ "$created" = 0 ]; then answer false "Wrong password for $ssid. Type it again." true
      else answer false "$ssid needs a password." true; fi ;;
    *"No network with SSID"*|*"not found"*|*"(10)"*)
      [ "$created" = 1 ] && [ -n "$newu" ] && nm connection delete uuid "$newu" >/dev/null
      answer false "$ssid is not in range right now." ;;
    *)
      [ "$created" = 1 ] && [ -n "$newu" ] && nm connection delete uuid "$newu" >/dev/null
      if [ "$rc" = 124 ] || [ "$rc" = 143 ]; then answer false "$ssid did not answer in time. Move closer or try again."
      else answer false "Could not connect to $ssid ($(printf '%s' "$out" | grep -v '^$' | tail -n1 | cut -c1-120))"; fi ;;
  esac
  return 1
}

# airplane mode. What was on before is remembered, so switching it off turns on only what was on (Bluetooth stays off if it was off).
AIR="$STATE/airplane"
bt_on() { timeout 5 bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; }
airplane() {
  case "$1" in
    on)
      [ -f "$AIR" ] && { echo ok; return 0; }
      w=off; [ "$(nm radio wifi)" = enabled ] && w=on
      b=off; bt_on && b=on
      printf 'wifi=%s\nbt=%s\n' "$w" "$b" > "$AIR"
      nm radio all off >/dev/null
      timeout 5 bluetoothctl power off >/dev/null 2>&1
      rfkill block bluetooth 2>/dev/null
      echo ok ;;
    off)
      [ -f "$AIR" ] || { echo ok; return 0; }
      w="$(sed -n 's/^wifi=//p' "$AIR")"; b="$(sed -n 's/^bt=//p' "$AIR")"
      rm -f "$AIR"
      nm radio wwan on >/dev/null
      [ "$w" = off ] || nm radio wifi on >/dev/null
      rfkill unblock bluetooth 2>/dev/null
      if [ "$b" = on ]; then sleep 1; timeout 5 bluetoothctl power on >/dev/null 2>&1; fi
      echo ok ;;
    *) if [ -f "$AIR" ]; then echo on; else echo off; fi ;;
  esac
}

diagnose() {
  f="$STATE/wifi-diagnose.txt"
  {
    echo "== $(date)"
    echo "== Wi-Fi card and driver"; lspci -k 2>/dev/null | grep -A3 -i -E "network|wireless|wi-fi"
    echo "== nmcli"; nm general status; nm device status; nm radio
    echo "== power saving (wifi.powersave: 2 = off, 3 = on)"; grep -rs powersave /etc/NetworkManager/ 2>/dev/null
    echo "== net-merge"; ps -o pid,rss,etime,cmd -C net-merge 2>/dev/null
    echo "== memory"; free -m
    echo "== the boot BEFORE this one (the one that froze): last kernel messages"
    journalctl -b -1 -k -n 80 --no-pager 2>/dev/null || echo "(no previous boot in the journal)"
    echo "== the boot before this one: NetworkManager and out-of-memory messages"
    journalctl -b -1 -n 60 --no-pager -u NetworkManager 2>/dev/null
    journalctl -b -1 --no-pager 2>/dev/null | grep -i -E "out of memory|oom|killed process|hung task|watchdog|iwlwifi|mt79|rtw89|ath1" | tail -n 40
  } > "$f" 2>&1
  echo "$f"
}

qr() {
  fail() { jq -n -c --arg m "$1" '{ok: false, msg: $m, password: "", rows: []}'; exit 0; }
  command -v qrencode >/dev/null 2>&1 || fail "qrencode is not installed"
  if [ "$1" = --hotspot ]; then u="$(nm -g connection.uuid connection show krmv-hotspot)"; else u="$(uuid_of "$1")"; fi
  [ -n "$u" ] || fail "This network is not saved."
  get() { timeout 10 nmcli --escape no -s -g "$1" connection show uuid "$u" 2>/dev/null | head -n1; }
  ssid="$1"; [ "$1" = --hotspot ] && ssid="$(get 802-11-wireless.ssid)"
  mgmt="$(get 802-11-wireless-security.key-mgmt)"; pass=""
  case "$mgmt" in
    '')          kind=nopass ;;
    wpa-psk|sae) kind=WPA; pass="$(get 802-11-wireless-security.psk)"; [ -n "$pass" ] || fail "Could not read the password." ;;
    *)           fail "This kind of network cannot be shared with a code." ;;
  esac
  esc() { printf '%s' "$1" | sed 's/[\\;,:"]/\\&/g'; }
  hidden=""; [ "$(get 802-11-wireless.hidden)" = yes ] && hidden="H:true;"
  rows="$(printf 'WIFI:T:%s;S:%s;P:%s;%s;' "$kind" "$(esc "$ssid")" "$(esc "$pass")" "$hidden" | qrencode -8 -l M -m 0 -t ASCII -o - | sed 's/\(.\)./\1/g')"
  [ -n "$rows" ] || fail "Could not make the code."
  { printf '%s\n' "$pass"; printf '%s\n' "$rows"; } | jq -R -s -c 'split("\n") | {ok: true, msg: "", password: .[0], rows: (.[1:] | map(select(length > 0)))}'
}

case "$1" in
  list)    list "$2" ;;
  join)    join "$2" "$3" ;;
  down)    nm connection down uuid "$2" >/dev/null; echo ok ;;
  forget)  nm connection delete uuid "$2" >/dev/null; echo ok ;;
  auto)    nm connection modify uuid "$2" connection.autoconnect "$3" >/dev/null; echo ok ;;
  power)   nm radio wifi "$2" >/dev/null; echo ok ;;
  radio)   [ "$(nm radio wifi)" = enabled ] && echo on || echo off ;;
  qr)      qr "$2" ;;
  airplane) airplane "$2" ;;
  diagnose) diagnose ;;
  *) echo "Usage: $0 list [scan] | join <ssid> [password] | down <uuid> | forget <uuid> | auto <uuid> yes|no | power on|off | radio | airplane on|off|state | diagnose"; exit 1 ;;
esac
