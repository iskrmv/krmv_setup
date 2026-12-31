#!/bin/sh
# hotspot.sh - Settings > Network > Hotspot: share the internet of a cable or a USB phone over Wi-Fi (NetworkManager).
#   hotspot.sh state             {"possible":..,"on":..,"name":"..","password":".."}
#   hotspot.sh on | off          "on" prints {"ok":true|false,"msg":"..."}
#   hotspot.sh set <name> <password>
# One Wi-Fi card cannot receive and share at the same time, so the internet has to come from somewhere else.
CON=krmv-hotspot
nm() { timeout 10 nmcli "$@" 2>/dev/null; }
answer() { jq -n -c --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }
get() { nm --escape no -s -g "$1" connection show "$CON" | head -n1; }
card() {             # the first Wi-Fi card that can be an access point
  nm -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" { print $1 }' | while read -r d; do
    [ "$(nm -g WIFI-PROPERTIES.AP device show "$d")" = yes ] && { echo "$d"; break; }
  done
}
exists() { nm -g connection.uuid connection show "$CON" >/dev/null; }
create() {           # create <card> <name> <password>
  nm connection add type wifi ifname "$1" con-name "$CON" autoconnect no ssid "$2" \
    802-11-wireless.mode ap 802-11-wireless.band bg ipv4.method shared ipv6.method disabled \
    wifi-sec.key-mgmt wpa-psk wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.psk "$3" >/dev/null
}
random() { LC_ALL=C tr -dc 'a-hjkmnp-z2-9' < /dev/urandom | head -c 10; }
isup() { nm -t -f NAME connection show --active | grep -Fxq "$CON"; }

case "$1" in
  state)
    c="$(card)"; on=false; isup && on=true
    name=""; pass=""
    if exists; then name="$(get 802-11-wireless.ssid)"; pass="$(get 802-11-wireless-security.psk)"; fi
    [ -n "$name" ] || name="$(uname -n)"
    jq -n -c --argjson possible "$([ -n "$c" ] && echo true || echo false)" --argjson on "$on" --arg name "$name" --arg pass "$pass" \
      '{possible: $possible, on: $on, name: $name, password: $pass}' ;;
  set)
    [ -n "$2" ] && [ "$(printf '%s' "$2" | wc -c)" -le 32 ] || { answer false "The name must have 1 to 32 characters."; exit 0; }
    n="$(printf '%s' "$3" | LC_ALL=C tr -d ' -~' | wc -c)"
    [ "${#3}" -ge 8 ] && [ "${#3}" -le 63 ] && [ "$n" = 0 ] || { answer false "The password needs at least 8 letters or digits."; exit 0; }
    c="$(card)"; [ -n "$c" ] || { answer false "This Wi-Fi card cannot share."; exit 0; }
    if exists; then nm connection modify "$CON" ssid "$2" wifi-sec.psk "$3" >/dev/null; else create "$c" "$2" "$3"; fi || { answer false "Could not save it."; exit 0; }
    if isup; then timeout 30 nmcli --wait 20 connection up "$CON" >/dev/null 2>&1; fi
    answer true "Saved." ;;
  on)
    c="$(card)"; [ -n "$c" ] || { answer false "This Wi-Fi card cannot share."; exit 0; }
    # where the internet comes from now, apart from the card that is going to share it
    from="$(ip -o route show default 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | grep -vx "$c" | head -n1)"
    [ -n "$from" ] || { answer false "Connect a network cable or a phone by USB first. Wi-Fi cannot receive and share at the same time."; exit 0; }
    command -v dnsmasq >/dev/null 2>&1 || { answer false "dnsmasq is not installed. Run the setup installer again."; exit 0; }
    nm radio wifi on >/dev/null
    exists || create "$c" "$(uname -n)" "$(random)" || { answer false "Could not create the hotspot."; exit 0; }
    if out="$(timeout 35 nmcli --wait 25 connection up "$CON" ifname "$c" 2>&1)"; then answer true "The hotspot is on."
    else answer false "The hotspot did not start ($(printf '%s' "$out" | tail -n1 | cut -c1-140))"; fi ;;
  off) nm connection down "$CON" >/dev/null; answer true "" ;;
  *) echo "Usage: $0 state | on | off | set <name> <password>"; exit 1 ;;
esac
exit 0
