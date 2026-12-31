#!/bin/sh
# Updates in the bar: how many packages have a newer version (official repositories + AUR).
#   updates.sh count            a number; nothing when it is switched off or there is no internet
#   updates.sh on | off | status
#   updates.sh install          (in a terminal) install them, then tell the bar
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
OFF="$STATE/updates-off"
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
  install)
    if command -v yay >/dev/null 2>&1; then yay -Syu; else sudo pacman -Syu; fi
    code=$?
    echo
    if [ "$code" != 0 ]; then echo "The update did not finish. The reason is in the lines above."
    elif [ ! -d "/usr/lib/modules/$(uname -r)" ]; then echo "Done. The kernel is new: restart the computer when it suits you."
    else echo "Done."; fi
    qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" ipc call updates refresh >/dev/null 2>&1
    printf 'Press Enter to close. '; read -r _ ;;
  *) echo "Usage: $0 count | on | off | status | install"; exit 1 ;;
esac
exit 0
