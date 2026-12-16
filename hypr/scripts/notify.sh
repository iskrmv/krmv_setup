#!/bin/sh
# notify.sh - notification settings (Settings > Notifications). The bar (theme/quickshell/Notifications.qml) reads them.
#   notify.sh get                     JSON: {dnd, seconds, position, sound, muted: [app names], apps: [every app seen]}
#   notify.sh set dnd|sound on|off    do not disturb / a short sound
#   notify.sh set seconds <0|5|10|20|30>   how long a popup stays (0 = until you close it)
#   notify.sh set position top-right|top-left|bottom-right|bottom-left
#   notify.sh mute|unmute <app>       hide (or show again) one app's notifications
#   notify.sh seen <app>              (the bar) remember an app that sent something, so Settings can list it
#   notify.sh test                    send a test notification
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
CONF="$STATE/notifications.conf"
MUTED="$STATE/notifications-muted.txt"
APPS="$STATE/notifications-apps.txt"
mkdir -p "$STATE"; touch "$MUTED" "$APPS"
val() { v="$(sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n1)"; echo "${v:-$2}"; }
put() { touch "$CONF"; grep -v "^$1=" "$CONF" > "$CONF.tmp"; echo "$1=$2" >> "$CONF.tmp"; mv "$CONF.tmp" "$CONF"; }
reload_bar() { qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" ipc call notify reload >/dev/null 2>&1 || true; }

case "${1:-get}" in
  get)
    jq -n -c --arg dnd "$(val dnd off)" --arg s "$(val seconds 10)" --arg p "$(val position top-right)" --arg snd "$(val sound off)" \
       --rawfile muted "$MUTED" --rawfile apps "$APPS" '
      { dnd: ($dnd == "on"), seconds: ($s | tonumber? // 10), position: $p, sound: ($snd == "on"),
        muted: ($muted | split("\n") | map(select(length > 0))), apps: ($apps | split("\n") | map(select(length > 0)) | unique) }' ;;
  set)
    case "$2:$3" in
      dnd:on|dnd:off|sound:on|sound:off) put "$2" "$3" ;;
      seconds:0|seconds:5|seconds:10|seconds:20|seconds:30) put seconds "$3" ;;
      position:top-right|position:top-left|position:bottom-right|position:bottom-left) put position "$3" ;;
      *) echo "bad value"; exit 1 ;;
    esac
    reload_bar ;;
  mute)   [ -n "$2" ] && { grep -qxF "$2" "$MUTED" || echo "$2" >> "$MUTED"; }; reload_bar ;;
  unmute) grep -vxF "$2" "$MUTED" > "$MUTED.tmp"; mv "$MUTED.tmp" "$MUTED"; reload_bar ;;
  seen)   [ -n "$2" ] && { grep -qxF "$2" "$APPS" || echo "$2" >> "$APPS"; } ;;
  test)   notify-send -a "Settings" -i preferences-system-notifications "Test notification" "This is how notifications look now." ;;
  *) echo "Usage: $0 get | set <key> <value> | mute|unmute <app> | seen <app> | test"; exit 1 ;;
esac
