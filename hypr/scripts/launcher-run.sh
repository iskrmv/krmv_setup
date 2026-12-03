#!/bin/bash
# Installed as /usr/local/bin/rofi-run. Used only by launcher.sh: the "run" mode of the launcher (TAB in the app list).
# It lists NOTHING and shows no message: the window shrinks to just the search box, like Spotlight. Type a command and press Enter: run-cmd opens it (terminal programs in your terminal, GUI programs directly).
# rofi calls this script with no argument to get the list, and with the typed text when you press Enter.
if [ -z "$1" ]; then
  printf '\0prompt\x1frun\n'          # nothing else: no list, no message, so the window is only the search box
  exit 0
fi
setsid -f run-cmd "$1" >/dev/null 2>&1 < /dev/null
exit 0
