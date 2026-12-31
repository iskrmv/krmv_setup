#!/bin/sh
# backup.sh - Settings > System > Backup: everything you changed in Settings, in one file (for a new install or another computer).
#   backup.sh export            writes ~/krmv-settings-<date>.tar.gz, prints {"ok":true|false,"msg":"..."}
#   backup.sh files             JSON list of such files in the home folder, Downloads, Documents and on USB drives
#   backup.sh import <file>     puts the settings back (the ones from before are kept in krmv-setup.before-restore) and applies them
# In it: display layouts, colours, fonts, shortcuts, widgets, sound, input, notifications, reminders, default apps.
# Not in it: Wi-Fi and other passwords, wallpapers, logs.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
S="$HOME/.config/hypr/scripts"
answer() { jq -n -c --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }

export_() {
  out="$HOME/krmv-settings-$(date +%Y-%m-%d).tar.gz"
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/state"
  cp -R "$STATE/." "$tmp/state/" 2>/dev/null
  rm -f "$tmp"/state/*.log "$tmp"/state/*.pid "$tmp"/state/*.tmp "$tmp"/state/*diagnose* "$tmp"/state/*diagnostics* "$tmp"/state/*.try.tsv "$tmp"/state/airplane
  cp "$HOME/.config/mimeapps.list" "$tmp/mimeapps.list" 2>/dev/null
  echo "krmv-setup settings 1" > "$tmp/krmv-settings"
  if tar -C "$tmp" -czf "$out" . 2>/dev/null; then answer true "Saved: ~/$(basename "$out")"; else answer false "Could not write $out"; fi
}

files() {
  { find "$HOME" "$HOME/Downloads" "$HOME/Documents" -maxdepth 1 -type f -name 'krmv-settings*.tar.gz'
    find /home/Usb "$HOME/Usb" "/run/media/$(id -un)" -maxdepth 3 -type f -name 'krmv-settings*.tar.gz'; } 2>/dev/null \
    | awk '!seen[$0]++' | jq -R -s -c 'split("\n") | map(select(length > 0))'
}

import() {
  f="$1"
  [ -f "$f" ] || { answer false "File not found."; exit 0; }
  # only plain files and folders with plain names: an archive from somebody else must not write anywhere else
  if ! tar -tzf "$f" >/dev/null 2>&1 || tar -tvzf "$f" | grep -qv '^[-d]' || tar -tzf "$f" | grep -qE '(^|/)\.\.(/|$)|^/'; then
    answer false "This is not a settings file."; exit 0
  fi
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  tar -C "$tmp" --no-same-owner --no-same-permissions -xzf "$f" 2>/dev/null
  if [ "$(cat "$tmp/krmv-settings" 2>/dev/null)" != "krmv-setup settings 1" ] || [ ! -d "$tmp/state" ]; then answer false "This is not a settings file."; exit 0; fi
  # shortcuts end up in the Hyprland config: only real key names are let through
  if [ -f "$tmp/state/binds.user.tsv" ]; then
    awk -F'\t' '$1 ~ /^[a-z0-9-]+$/ && $2 ~ /^[A-Za-z0-9_ +:]+$/' "$tmp/state/binds.user.tsv" > "$tmp/b" && mv "$tmp/b" "$tmp/state/binds.user.tsv"
  fi
  rm -rf "$STATE.before-restore"
  mkdir -p "$STATE" && cp -R "$STATE" "$STATE.before-restore" && cp -R "$tmp/state/." "$STATE/" || { answer false "Could not write to $STATE"; exit 0; }
  if [ -f "$tmp/mimeapps.list" ]; then
    [ -f "$HOME/.config/mimeapps.list" ] && cp "$HOME/.config/mimeapps.list" "$STATE.before-restore/mimeapps.list"
    cp "$tmp/mimeapps.list" "$HOME/.config/mimeapps.list"
  fi
  answer true "Settings restored."
  # apply: the files that are made from the settings, then Hyprland, then the bar (it starts again and reads everything)
  (
    sh "$S/gen-binds.sh"; sh "$S/appearance.sh" apply; sh "$S/power.sh" apply; sh "$S/mouse.sh" restore; sh "$S/nightmode.sh" restore
    hyprctl reload
    sleep 1
    qs kill -p "$HOME/.config/hypr/theme/quickshell/shell.qml"; sleep 0.5
    setsid qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" &
  ) >/dev/null 2>&1 < /dev/null &
}

case "$1" in
  export) export_ ;;
  files)  files ;;
  import) import "$2" ;;
  *) echo "Usage: $0 export | files | import <file>"; exit 1 ;;
esac
