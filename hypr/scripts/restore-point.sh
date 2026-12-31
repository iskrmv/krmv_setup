#!/bin/sh
# restore-point.sh - run by pacman as root before every update (/etc/pacman.d/hooks/krmv-restore-point.hook, set up by install.sh).
# It writes down which version of every package is installed. Settings > System > Updates > Undo (scripts/updates.sh undo) goes back to it.
DIR="${KRMV_RESTORE:-/var/lib/krmv-restore}"
[ -e "$DIR/skip" ] && exit 0                                    # an undo is running: that is not an update
mkdir -p "$DIR"
# yay installs in several steps (official packages, then the AUR): all of one evening's update belong to the same point
[ -n "$(find "$DIR" -name '*.txt' -mmin -30 2>/dev/null | head -n1)" ] && exit 0
pacman -Q > "$DIR/$(date +%s).txt" 2>/dev/null
# the five newest are kept
find "$DIR" -name '*.txt' | sort -r | tail -n +6 | while read -r f; do rm -f "$f"; done
exit 0
