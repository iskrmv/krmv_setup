#!/bin/sh
# camwatch.sh - tells the bar which apps have the camera open: one line per change, the names separated by commas (empty = nobody).
# It sleeps until a camera is opened, closed, plugged in or pulled out (inotify and udev events), nothing is asked every few seconds.
command -v inotifywait >/dev/null 2>&1 || { echo; exec sleep infinity; }
last="-"
check() {
  names=""
  for p in $(fuser /dev/video* 2>/dev/null); do
    n="$(cat "/proc/$p/comm" 2>/dev/null)"
    case "$n" in ''|wireplumber) continue ;; esac
    case ",$names," in *",$n,"*) ;; *) names="${names:+$names,}$n" ;; esac
  done
  [ "$names" = "$last" ] || { last="$names"; echo "$names"; }
}
fifo="$(mktemp -u "${XDG_RUNTIME_DIR:-/tmp}/krmv-cam.XXXXXX")"; mkfifo -m 600 "$fifo" || exit 1
kids=""
# shellcheck disable=SC2329,SC2086
stop() { trap - EXIT HUP INT TERM; [ -n "$kids" ] && kill $kids 2>/dev/null; rm -f "$fifo"; exit 0; }
trap stop EXIT HUP INT TERM
exec 3<> "$fifo"
udevadm monitor --udev --subsystem-match=video4linux > "$fifo" 2>/dev/null &
kids="$!"; udev="$kids"
while :; do
  watch=""
  set -- /dev/video*
  if [ -e "$1" ]; then inotifywait -q -m -e open -e close "$@" > "$fifo" 2>/dev/null & watch="$!"; kids="$udev $watch"; fi
  check
  while IFS= read -r line <&3; do
    case "$line" in
      UDEV*) sleep 1; break ;;                       # a camera came or went: watch the new list
      /dev/*) sleep 0.4; check ;;                    # (a program that only looks which cameras there are is gone by now)
    esac
  done
  [ -n "$watch" ] && kill "$watch" 2>/dev/null
done
