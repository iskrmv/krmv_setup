#!/bin/sh
# App launcher (ALT + SPACE, or the button in the bar).
#   - type letters: apps that START with them come first, looser guesses below
#   - TAB: the "run" mode. Nothing is listed: type a command and press Enter and it opens. Terminal programs
#     (btop, tork, nvim ...) open in your terminal, GUI programs start directly. TAB again goes back to the apps.
#     Type  run <command>  to always open it in the terminal and keep the window until you press Enter.
#   - the same works in the app list: type  run <command>  and press Enter
# The "run" mode is /usr/local/bin/rofi-run (see launcher-run.sh): a rofi script mode that has no entries.
# pressed again while it is open: close it
if pkill -f "^/usr/bin/rofi .*-show drun" 2>/dev/null; then exit 0; fi
exec rofi -show drun -modes "drun,run:/usr/local/bin/rofi-run" \
  -kb-mode-next "Tab,Shift+Right" -kb-element-next "Alt+Down" \
  -run-command "run-cmd {cmd}" -run-shell-command "run-cmd run {cmd}"
# (no -mesg here on purpose: the app list keeps exactly the look it had)
