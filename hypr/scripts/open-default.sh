#!/bin/sh
# Opens your DEFAULT app for a role. The defaults are chosen in SUPER + I > Apps; scripts/default-apps.py finds and starts the app.
# Usage: open-default.sh terminal|browser|files|editor|documents|sheets|slides|video|audio|image|pdf|archive|camera [arguments]
role="$1"; [ $# -gt 0 ] && shift
S="$HOME/.config/hypr/scripts"
case "$role" in
  terminal) exec sh "$S/run-in-terminal.sh" "$@" ;;
  camera)
    for c in snapshot cheese kamoso guvcview; do command -v "$c" >/dev/null 2>&1 && exec "$c" "$@"; done
    notify-send "Camera" "No camera app found. Run the setup installer again (it installs snapshot)."; exit 1 ;;
  '') echo "Usage: $0 terminal|browser|files|editor|documents|sheets|slides|video|audio|image|pdf|archive|camera [arguments]"; exit 1 ;;
  *) exec python3 "$S/default-apps.py" launch "$role" "$@" ;;
esac
