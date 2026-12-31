#!/bin/sh
# Android apps without an emulator: Android Translation Layer (ATL), the package from Flathub.
# It is young: simple open source apps often work, apps that need Google services or are made only for phones (ARM) do not.
#   android.sh state             {"ready": bool, "apps": [{pkg, name}]}
#   android.sh setup             (in a terminal) download ATL, a few hundred MB
#   android.sh files             the .apk files in the usual folders (JSON list)
#   android.sh add <file.apk>    copy it and put it in the app launcher
#   android.sh open <file.apk>   what a double click does: add it, then start it
#   android.sh run <package> | remove <package>
# An app can see its own data and ~/Downloads, not the rest of your files.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
S="$HOME/.config/hypr/scripts"
ATL=io.gitlab.android_translation_layer.BaseApp
LIB="${HOME:?}/.local/share/krmv-setup/android"
APPS="${HOME:?}/.local/share/applications"

answer() { jq -n -c --argjson ok "$1" --arg msg "$2" '{ok: $ok, msg: $msg}'; }
say()    { if [ -f "$3" ]; then notify-send -a "Android apps" -i "$3" "$1" "$2"; else notify-send -a "Android apps" "$1" "$2"; fi; }   # title, text, picture
ready()  { command -v flatpak >/dev/null 2>&1 && flatpak info "$ATL" >/dev/null 2>&1; }
pkg_ok() { case "$1" in ''|*[!A-Za-z0-9_.]*|.*|*..*) return 1 ;; esac; }
bar()    { qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" ipc call settings openPage 7 >/dev/null 2>&1; }

add() {              # sets $pkg; the message for the person is in $msg
  [ -f "$1" ] || { msg="File not found."; return 1; }
  tmp="$(mktemp -d)" || return 1
  add_from "$1"; r=$?
  rm -f "${tmp:?}/icon" "${tmp:?}/icon.png"; rmdir "$tmp"
  return $r
}
add_from() {
  info="$(python3 -I "$S/apk-info.py" "$1" "$tmp/icon" 2>/dev/null)"
  pkg="$(printf '%s' "$info" | jq -r '.pkg // ""' 2>/dev/null)"
  pkg_ok "$pkg" || { msg="This is not an Android app (.apk)."; return 1; }
  name="$(printf '%s' "$info" | jq -r '.name')"
  # apps with native code need a version for this kind of processor
  case "$(uname -m)" in x86_64) want=x86_64 ;; aarch64) want=arm64-v8a ;; *) want=none ;; esac
  if [ "$(printf '%s' "$info" | jq -r --arg w "$want" '(.abis | length) == 0 or (.abis | index($w) != null)')" != true ]; then
    msg="$name is made for phones only. Look for an x86_64 or universal .apk of it."; return 1
  fi
  mkdir -p "$LIB" "$APPS"
  { cp "$1" "$LIB/$pkg.apk.new" && mv "$LIB/$pkg.apk.new" "$LIB/$pkg.apk"; } || { msg="Could not copy the file."; return 1; }
  icon=application-x-executable
  if [ -s "$tmp/icon" ]; then
    icon="$LIB/$pkg.png"
    if command -v magick >/dev/null 2>&1 && magick "$tmp/icon" -resize 256x256 "png:$tmp/icon.png" 2>/dev/null; then cp "$tmp/icon.png" "$icon"
    else cp "$tmp/icon" "$icon"; fi
  fi
  printf '%s\n' '[Desktop Entry]' 'Type=Application' "Name=$(printf '%s' "$name" | sed 's/\\/\\\\/g')" 'Comment=Android app' \
    "Exec=sh \"$S/android.sh\" run $pkg" "Icon=$icon" 'Terminal=false' 'Categories=Utility;' 'Keywords=android;apk;' \
    > "$APPS/krmv-android-$pkg.desktop"
  msg="$name is in the app launcher now."
}

run() {
  if ! pkg_ok "$1" || [ ! -f "$LIB/$1.apk" ]; then say "This app is not here any more"; exit 1; fi
  ready || { say "Android apps are not set up yet" "Settings > Apps > Android apps"; bar; exit 1; }
  name="$(sed -n 's/^Name=//p' "$APPS/krmv-android-$1.desktop" 2>/dev/null | head -n1)"; [ -n "$name" ] || name="$1"
  mkdir -p "$STATE"; begin="$(date +%s)"
  flatpak run --nofilesystem=home --filesystem="$LIB:ro" --filesystem=xdg-download "$ATL" "$LIB/$1.apk" > "$STATE/android.log" 2>&1
  code=$?
  # it stopped by itself right after the start: say so, a click that does nothing helps nobody
  if [ "$code" != 0 ] && [ $(( $(date +%s) - begin )) -lt 20 ]; then
    say "$name does not work here" "Not every Android app is supported yet." "$LIB/$1.png"
  fi
}

case "$1" in
  state)
    if ready; then r=true; else r=false; fi
    for f in "$APPS"/krmv-android-*.desktop; do
      [ -f "$f" ] || continue
      p="${f##*/krmv-android-}"; printf '%s\t%s\n' "${p%.desktop}" "$(sed -n 's/^Name=//p' "$f" | head -n1)"
    done | jq -R -s -c --argjson r "$r" '{ready: $r, apps: (split("\n") | map(select(length > 0) | split("\t") | {pkg: .[0], name: .[1]}) | sort_by(.name | ascii_downcase))}' ;;
  setup)
    echo "This downloads Android Translation Layer from Flathub."; echo
    { command -v flatpak >/dev/null 2>&1 || sudo pacman -S --needed flatpak; } \
      && flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo \
      && flatpak install --user -y flathub "$ATL"
    echo
    if ready; then echo "Done. Open an .apk file, or add one in Settings > Apps."; else echo "It did not finish. The reason is in the lines above."; fi
    printf 'Press Enter to close. '; read -r _; bar ;;
  files)
    { find "$HOME" -maxdepth 1 -type f -iname '*.apk'
      find "$HOME/Downloads" "$HOME/Documents" /home/Usb "$HOME/Usb" "/run/media/$(id -un)" -maxdepth 3 -type f -iname '*.apk'; } 2>/dev/null \
      | awk '!seen[$0]++' | jq -R -s -c 'split("\n") | map(select(length > 0))' ;;
  add)    if add "$2"; then answer true "$msg"; else answer false "$msg"; fi ;;
  open)
    if ! ready; then say "Android apps are not set up yet" "Press Set up, then open the file again."; bar; exit 0; fi
    if add "$2"; then run "$pkg"; else say "This app cannot be opened" "$msg"; fi ;;
  run)    run "$2" ;;
  remove)
    pkg_ok "$2" || exit 1
    rm -f "${LIB:?}/${2:?}.apk" "${LIB:?}/${2:?}.png" "${APPS:?}/krmv-android-${2:?}.desktop"
    answer true "Removed." ;;
  *) echo "Usage: $0 state | setup | files | add <file> | open <file> | run <package> | remove <package>"; exit 1 ;;
esac
