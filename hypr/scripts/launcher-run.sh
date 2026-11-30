#!/bin/bash
# Installed as /usr/local/bin/rofi-run. Used only by launcher.sh: the "run" mode of the launcher (TAB in the app list).
# It lists NOTHING to pick from (no command-line programs, nothing that looks like a search). Type a command and press Enter: run-cmd opens it (terminal programs in your terminal, GUI programs directly).
# rofi calls this script with no argument to get the list, and with the typed text when you press Enter.
if [ -z "$1" ]; then
  printf '\0prompt\x1frun\n'
  # (no < > & in this text: rofi reads it as markup, and a broken tag makes the whole message disappear)
  printf '\0message\x1fType a command, then press Enter   |   Tab: apps\n'
  exit 0
fi
setsid -f run-cmd "$1" >/dev/null 2>&1 < /dev/null
exit 0
