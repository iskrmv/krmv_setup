#!/bin/sh
# vpn.sh - VPNs through NetworkManager (Settings > Network > VPN): OpenVPN (.ovpn) and WireGuard (.conf) files.
#   vpn.sh list               JSON: [{name, uuid, type, active}]
#   vpn.sh up|down <uuid>     connect / disconnect (prints {"ok":..,"msg":..})
#   vpn.sh files              JSON: .ovpn and .conf files in Downloads, Documents and your home folder (to pick one to add)
#   vpn.sh import <file>      add a VPN from a file (prints {"ok":..,"msg":..})
#   vpn.sh delete <uuid>      remove it
# OpenVPN needs the package networkmanager-openvpn (install.sh installs it); WireGuard is built into NetworkManager.
answer() { jq -n -c --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }

list() {
  active="$(timeout 10 nmcli -t -f UUID connection show --active 2>/dev/null)"
  timeout 10 nmcli -t -f UUID,TYPE,NAME connection show 2>/dev/null | awk -F: -v act="$active" '
    BEGIN { n = split(act, a, "\n"); for (i = 1; i <= n; i++) on[a[i]] = 1 }
    $2 == "vpn" || $2 == "wireguard" { name = $3; for (i = 4; i <= NF; i++) name = name ":" $i; gsub(/\\:/, ":", name)
      printf "%s\t%s\t%s\t%d\n", $1, $2, name, ($1 in on) ? 1 : 0 }' |
    jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | { uuid: .[0], type: (if .[1] == "wireguard" then "WireGuard" else "OpenVPN / other" end), name: .[2], active: (.[3] == "1") })'
}

up() {
  out="$(timeout 40 nmcli --wait 30 connection up uuid "$1" 2>&1)"; rc=$?
  if [ "$rc" = 0 ]; then answer true "Connected"; return 0; fi
  case "$out" in
    *[Ss]ecrets*|*assword*) answer false "It needs a password or a key. Open it once with:  nmcli --ask connection up uuid $1" ;;
    *) answer false "Could not connect: $(printf '%s' "$out" | grep -v '^$' | tail -n1 | cut -c1-140)" ;;
  esac
}

files() {
  for d in "$HOME/Downloads" "$HOME/Documents" "$HOME"; do
    [ -d "$d" ] && find "$d" -maxdepth 2 -type f \( -iname '*.ovpn' -o -iname '*.conf' \) -size -200k 2>/dev/null
  done | while IFS= read -r f; do
    case "$f" in *.conf|*.CONF) grep -qs '^\[Interface\]' "$f" || continue ;; esac          # only WireGuard .conf files
    echo "$f"
  done | awk '!seen[$0]++' | jq -R -s -c 'split("\n") | map(select(length > 0))'
}

import() {
  f="$1"
  [ -f "$f" ] || { answer false "File not found."; return 1; }
  case "$f" in
    *.ovpn|*.OVPN) t=openvpn
      [ -e /usr/lib/NetworkManager/VPN/nm-openvpn-service.name ] || { answer false "OpenVPN support is missing: run the setup installer again (networkmanager-openvpn)."; return 1; } ;;
    *) t=wireguard ;;
  esac
  out="$(timeout 20 nmcli connection import type "$t" file "$f" 2>&1)" || { answer false "Could not add it: $(printf '%s' "$out" | tail -n1 | cut -c1-140)"; return 1; }
  # WireGuard connects at once after import: a VPN you just added should not switch itself on
  u="$(printf '%s' "$out" | grep -o '[0-9a-f]\{8\}-[0-9a-f-]\{27\}' | head -n1)"
  if [ -n "$u" ]; then
    timeout 10 nmcli connection modify uuid "$u" connection.autoconnect no >/dev/null 2>&1
    [ "$t" = wireguard ] && timeout 10 nmcli connection down uuid "$u" >/dev/null 2>&1
  fi
  answer true "Added. Switch it on in the list."
}

case "${1:-list}" in
  list)   list ;;
  up)     up "$2" ;;
  down)   timeout 20 nmcli connection down uuid "$2" >/dev/null 2>&1; answer true "Disconnected" ;;
  files)  files ;;
  import) import "$2" ;;
  delete) timeout 10 nmcli connection delete uuid "$2" >/dev/null 2>&1 || pkexec nmcli connection delete uuid "$2" >/dev/null 2>&1; answer true "Removed" ;;
  *) echo "Usage: $0 list | up <uuid> | down <uuid> | files | import <file> | delete <uuid>"; exit 1 ;;
esac
