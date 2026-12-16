#!/bin/sh
# netmerge.sh - looks after net-merge (https://github.com/net-merge/net-merge): Wi-Fi + phone / Ethernet at the same time.
#
#   netmerge.sh state           JSON for Settings > Network: installed, version, latest, update, running, autostart
#   netmerge.sh start | stop    start the tray (or switch merging back on) / quit it and clean up its routes
#   netmerge.sh run             (used by start) runs the tray and starts it again if it crashes; never more than
#                               1.5 GB of memory (old versions leaked memory until the laptop froze)
#   netmerge.sh update          installs the newest release (one password dialog), restarts it if it was running
#   netmerge.sh check           asks GitHub for the newest version (at most every 6 hours, remembered)
#   netmerge.sh autostart on|off   start it at login (conf/autostart.lua runs `netmerge.sh boot`)
#   netmerge.sh boot            start it if autostart is on, and check for an update in the background
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
mkdir -p "$STATE"
BIN="${KRMV_NETMERGE_BIN:-/usr/local/bin/net-merge}"
REPO="https://github.com/net-merge/net-merge"
LOG="$STATE/net-merge.log"
STOP="$STATE/net-merge.stop"                   # set when YOU stop it: then the supervisor does not start it again
LATEST="$STATE/net-merge.latest"               # newest version seen on GitHub + when it was checked

have() { command -v net-merge >/dev/null 2>&1 || [ -x "$BIN" ]; }
nmbin() { command -v net-merge 2>/dev/null || echo "$BIN"; }
version() { timeout 5 "$(nmbin)" version 2>/dev/null | awk '{ v = $NF; sub(/^v/, "", v); print v }'; }
running() { pgrep -x net-merge >/dev/null 2>&1; }
newer() {      # newer A B: is version A newer than B?
  [ -n "$1" ] && [ -n "$2" ] && [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" = "$1" ]
}

check() {      # prints the newest version (from the cache when it is younger than 6 hours)
  now="$(date +%s)"
  if [ -s "$LATEST" ] && [ "${1:-}" != force ]; then
    read -r v when < "$LATEST"
    [ $((now - ${when:-0})) -lt 21600 ] && { echo "$v"; return 0; }
  fi
  # the "latest" page redirects to .../tag/v0.4.6: no API key, no rate limit
  url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' --max-time 10 "$REPO/releases/latest" 2>/dev/null)"
  v="${url##*/tag/}"; v="${v#v}"
  case "$v" in [0-9]*.[0-9]*) echo "$v $now" > "$LATEST"; echo "$v" ;; *) [ -s "$LATEST" ] && awk '{ print $1 }' "$LATEST" ;; esac
}

state() {
  inst=false; have && inst=true
  run=false; running && run=true
  auto=false; [ -f "$STATE/net-merge.autostart" ] && auto=true
  v=""; [ "$inst" = true ] && v="$(version)"
  l=""; [ -s "$LATEST" ] && l="$(awk '{ print $1 }' "$LATEST")"
  upd=false; newer "$l" "$v" && upd=true
  jq -n -c --argjson i "$inst" --argjson r "$run" --argjson a "$auto" --arg v "$v" --arg l "$l" --argjson u "$upd" \
    '{installed: $i, running: $r, autostart: $a, version: $v, latest: $l, update: $u}'
}

run() {        # the supervisor: started once, keeps the tray alive until you stop it
  rm -f "$STOP"
  fails=0; first=$(date +%s)
  while :; do
    echo "$(date '+%F %T') start" >> "$LOG"
    # a memory limit: if net-merge ever leaks again, only net-merge is stopped, not the whole laptop
    if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -q -p MemoryMax=1500M -p MemorySwapMax=0 true >/dev/null 2>&1; then
      systemd-run --user --scope -q -p MemoryMax=1500M -p MemorySwapMax=0 "$(nmbin)" tray >> "$LOG" 2>&1; rc=$?
    else
      "$(nmbin)" tray >> "$LOG" 2>&1; rc=$?
    fi
    echo "$(date '+%F %T') exit $rc" >> "$LOG"
    [ -f "$STOP" ] && break                          # you stopped it
    [ "$rc" = 0 ] && break                           # "Quit" in its own tray menu
    timeout 10 "$(nmbin)" cleanup >> "$LOG" 2>&1     # a crash can leave routes behind: then the internet "stops working"
    now=$(date +%s)
    if [ $((now - first)) -gt 600 ]; then fails=0; first=$now; fi
    fails=$((fails + 1))
    if [ "$fails" -ge 5 ]; then
      notify-send -a "Net-merge" "Net-merge" "It stopped 5 times in 10 minutes, so it stays off now. Details: $LOG" 2>/dev/null
      break
    fi
    sleep 3
  done
  tail -n 300 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
}

start() {
  have || { echo "net-merge is not installed"; return 1; }
  if running; then timeout 5 "$(nmbin)" on >/dev/null 2>&1; return 0; fi
  rm -f "$STOP"
  setsid sh "$0" run >/dev/null 2>&1 < /dev/null &
}

stop() {
  touch "$STOP"
  timeout 5 "$(nmbin)" quit >/dev/null 2>&1
  i=0; while running && [ $i -lt 6 ]; do sleep 0.5; i=$((i + 1)); done
  running && pkill -x net-merge
  timeout 10 "$(nmbin)" cleanup >/dev/null 2>&1
  return 0
}

update() {
  l="$(check force)"
  [ -n "$l" ] || { echo "Could not reach GitHub. Is the internet on?"; return 1; }
  v="$(version)"
  if have && ! newer "$l" "$v"; then echo "Already the newest version ($v)."; return 0; fi
  arch="$(uname -m)"; tmp="$(mktemp -d)"
  if ! curl -fsSL --max-time 120 "$REPO/releases/download/v$l/net-merge-linux-$arch.tar.gz" | tar -xz -C "$tmp" net-merge 2>/dev/null; then
    curl -fsSL --max-time 120 "$REPO/releases/latest/download/net-merge-linux-$arch.tar.gz" | tar -xz -C "$tmp" net-merge 2>/dev/null \
      || { rm -rf "$tmp"; echo "The download failed."; return 1; }
  fi
  was=false; running && { was=true; stop; }
  # installing + giving it its network rights again (a new file loses them) = one password dialog
  if pkexec sh -c 'install -m 755 "$1" /usr/local/bin/net-merge && setcap cap_net_admin,cap_net_raw+ep /usr/local/bin/net-merge' sh "$tmp/net-merge"; then
    rm -rf "$tmp"
    [ "$was" = true ] && start
    echo "Updated to $l."
  else
    rm -rf "$tmp"
    [ "$was" = true ] && start
    echo "Cancelled."; return 1
  fi
}

case "${1:-state}" in
  state)  state ;;
  start)  start ;;
  stop)   stop ;;
  run)    run ;;
  check)  check "$2" ;;
  update) update ;;
  autostart)
    if [ "$2" = on ]; then touch "$STATE/net-merge.autostart"; else rm -f "$STATE/net-merge.autostart"; fi ;;
  boot)
    [ -f "$STATE/net-merge.autostart" ] && have && ! running && start
    (sleep 60; check >/dev/null 2>&1) >/dev/null 2>&1 &
    ;;
  *) echo "Usage: $0 state | start | stop | update | check | autostart on|off | boot"; exit 1 ;;
esac
