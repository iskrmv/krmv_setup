#!/bin/sh
# Updates in the bar: how many packages have a newer version (official repositories + AUR).
#   updates.sh count            a number; nothing when it is switched off or there is no internet
#   updates.sh on | off | status
#   updates.sh install          (in a terminal) install them, then tell the bar
#   updates.sh last             the last update that can be undone: {"date":"30 December, 21:14","count":42}, count 0 = nothing to undo
#   updates.sh undo             (in a terminal) put the packages of the last update back to the versions from before
# The versions are written down before every update by scripts/restore-point.sh. The old packages come from the download cache or from
# archive.archlinux.org. Your files and settings are not touched.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
OFF="$STATE/updates-off"
POINTS="${KRMV_RESTORE:-/var/lib/krmv-restore}"
CACHE="${KRMV_CACHE:-/var/cache/pacman/pkg}"
ARCHIVE="${KRMV_ARCHIVE:-https://archive.archlinux.org/packages}"

# "name old new" for every package that has another version now, or is gone
changed() { pacman -Q 2>/dev/null | awk 'NR == FNR { now[$1] = $2; next } now[$1] != $2 { print $1, $2, (now[$1] == "" ? "-" : now[$1]) }' - "$1"; }
newest() { find "$POINTS" -name '*.txt' 2>/dev/null | sort -r | while read -r f; do [ -n "$(changed "$f")" ] && { echo "$f"; break; }; done; }
stamp() { b="$(basename "$1" .txt)"; LC_TIME=C date -d "@$b" "+%-d %B, %H:%M"; }
# where the old package is: a file in the caches, or its address in the Arch Linux archive
package() {
  for f in "$CACHE/$1-$2"-*.pkg.tar.zst "$CACHE/$1-$2"-*.pkg.tar.xz; do [ -f "$f" ] && { echo "$f"; return 0; }; done
  f="$(find "$HOME/.cache/yay" -maxdepth 2 -type f -name "$1-$2-*.pkg.tar.*" ! -name '*.sig' 2>/dev/null | head -n1)"
  [ -n "$f" ] && { echo "$f"; return 0; }
  v="$(printf '%s' "$2" | sed 's/:/%3A/g; s/+/%2B/g')"; n="$(printf '%s' "$1" | sed 's/+/%2B/g')"
  first="$(printf '%s' "$1" | cut -c1)"
  for arch in x86_64 any; do
    u="$ARCHIVE/$first/$n/$n-$v-$arch.pkg.tar.zst"
    curl -fsIL --max-time 20 -o /dev/null "$u" && { echo "$u"; return 0; }
  done
  return 1
}
undo() {
  f="$(newest)"
  [ -n "$f" ] || { echo "There is no update to undo."; return 0; }
  echo "The update of $(stamp "$f") is undone. These packages go back to their old versions:"; echo
  list="$(changed "$f")"
  printf '%s\n' "$list" | awk '{ printf "  %-34s %s  ->  %s\n", $1, ($3 == "-" ? "(removed)" : $3), $2 }'
  echo; echo "Looking for the old packages..."
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  printf '%s\n' "$list" | while read -r name old _; do
    if p="$(package "$name" "$old")"; then echo "$p" >> "$tmp/found"; else echo "$name $old" >> "$tmp/missing"; fi
  done
  [ -s "$tmp/found" ] || { echo "None of the old packages could be found. Is the internet on?"; return 1; }
  if [ -s "$tmp/missing" ]; then
    echo; echo "Not available any more, they keep their present version (mostly AUR packages):"; sed 's/^/  /' "$tmp/missing"
  fi
  echo
  # pacman shows the list once more and asks before it changes anything
  sudo touch "$POINTS/skip" || return 1
  # shellcheck disable=SC2046
  sudo pacman -U $(cat "$tmp/found"); code=$?
  sudo rm -f "$POINTS/skip"
  echo
  if [ "$code" != 0 ]; then echo "Nothing was changed. The reason is in the lines above."; return 1; fi
  sudo rm -f "$f"
  echo "Done. Restart the computer now. The updates are offered again later: wait a few days before you install them."
}
case "$1" in
  count)
    [ -e "$OFF" ] && exit 0
    repo="$(timeout 120 checkupdates 2>/dev/null)"; code=$?
    [ "$code" = 0 ] || [ "$code" = 2 ] || exit 0                 # 2 = everything is up to date, anything else = could not look
    aur=""; command -v yay >/dev/null 2>&1 && aur="$(timeout 60 yay -Qua 2>/dev/null)"
    printf '%s\n%s\n' "$repo" "$aur" | grep -c . ;;
  on)     rm -f "$OFF" ;;
  off)    mkdir -p "$STATE"; touch "$OFF" ;;
  status) [ -e "$OFF" ] && echo off || echo on ;;
  last)
    f="$(newest)"
    if [ -n "$f" ]; then jq -n -c --arg d "$(stamp "$f")" --argjson n "$(changed "$f" | grep -c .)" '{date: $d, count: $n}'; else echo '{"date":"","count":0}'; fi ;;
  undo)
    undo
    printf 'Press Enter to close. '; read -r _ ;;
  install)
    if command -v yay >/dev/null 2>&1; then yay -Syu; else sudo pacman -Syu; fi
    code=$?
    echo
    if [ "$code" != 0 ]; then echo "The update did not finish. The reason is in the lines above."
    elif [ ! -d "/usr/lib/modules/$(uname -r)" ]; then echo "Done. The kernel is new: restart the computer when it suits you."
    else echo "Done."; fi
    qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" ipc call updates refresh >/dev/null 2>&1
    printf 'Press Enter to close. '; read -r _ ;;
  *) echo "Usage: $0 count | on | off | status | install | last | undo"; exit 1 ;;
esac
exit 0
