#!/bin/sh
# yazi-open.sh <files...> - what Enter does in yazi (see theme/yazi/yazi.toml).
# Each file is opened with the app chosen in Settings > Apps (the system default: the same one Dolphin and other file managers use).
# Only when no default is set for that kind of file, a sensible app is used: text in Neovim (in a terminal window), video and music
# in mpv, images in swayimg, PDFs in zathura.
# The kind of file is taken from its NAME (the ending), never by reading it: reading a big file on the phone (MTP) is slow.
MIME_DIR="${MIME_DIR:-/usr/share/mime}"
APP_DIRS="${APP_DIRS:-$HOME/.local/share/applications /usr/local/share/applications /usr/share/applications}"
S="$HOME/.config/hypr/scripts"

ext_mime() {         # ext_mime <file> -> the MIME type for its ending (empty when unknown)
  e="${1##*.}"; [ "$e" = "$1" ] && return 0
  e="$(printf '%s' "$e" | tr 'A-Z' 'a-z')"
  awk -F: -v e="$e" '$1 !~ /^#/ { if (tolower($3) == "*." e) { print $2; exit } }' "$MIME_DIR/globs2" 2>/dev/null
}
launch() {           # launch <desktop file name> <file>: starts the app from its launcher, detached
  for d in $APP_DIRS; do
    if [ -f "$d/$1" ]; then
      if command -v gio >/dev/null 2>&1; then setsid -f gio launch "$d/$1" "$2" >/dev/null 2>&1 </dev/null; return 0; fi
    fi
  done
  setsid -f xdg-open "$2" >/dev/null 2>&1 </dev/null
}

for f in "$@"; do
  mime="$(ext_mime "$f")"
  [ -n "$mime" ] || mime="$(xdg-mime query filetype "$f" 2>/dev/null)"        # no known ending: ask the system
  def=""
  [ -n "$mime" ] && def="$(xdg-mime query default "$mime" 2>/dev/null)"
  if [ -n "$def" ]; then launch "$def" "$f"; continue; fi
  case "$mime" in
    text/*|application/json|application/x-shellscript|application/toml|application/xml|inode/x-empty)
      setsid -f sh "$S/run-in-terminal.sh" nvim "$f" >/dev/null 2>&1 </dev/null ;;
    video/*|audio/*) setsid -f mpv --force-window=yes "$f" >/dev/null 2>&1 </dev/null ;;
    image/*)         setsid -f swayimg "$f" >/dev/null 2>&1 </dev/null ;;
    application/pdf) setsid -f zathura "$f" >/dev/null 2>&1 </dev/null ;;
    *)               setsid -f xdg-open "$f" >/dev/null 2>&1 </dev/null ;;
  esac
done
