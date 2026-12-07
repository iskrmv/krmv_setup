#!/bin/sh
# Phone (MTP) automount: plug the phone in, unlock it and choose "File transfer" - it appears in ~/Phone, ready for yazi.
#   phone-mount.sh watch      the background watcher (started at login by conf/autostart.lua)
#   phone-mount.sh mount      mount now            phone-mount.sh umount     unmount (safe to unplug afterwards)
#   phone-mount.sh toggle     switch the automatic mounting on / off          phone-mount.sh status     on | off
#   phone-mount.sh diagnose   collect everything needed to find out why it does not work (copied to the clipboard)
# adb and the file mount share one USB cable, and they are kept from disturbing each other automatically (nothing to switch):
#   - the automatic mount waits until adb has finished connecting to the phone, never starts while scrcpy is running,
#     and tries only 3 times (a failed open of a locked phone can reset its USB connection, which cuts adb);
#   - when a phone has adb and anything was mounted or unmounted, adb is checked a few seconds later and reconnected if it lost the phone.
# USB sticks are NOT touched: only phones, tablets and players that speak MTP.
# The phone is mounted with jmtpfs (package jmtpfs) in ~/Phone; there is one folder per storage inside it.
# Log: ~/.local/state/krmv-setup/phone-mount.log
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
# Where the phone appears: ~/Phone (default) or /home/Phone (chosen in Settings > System > Phone, saved in phone-dir)
MP="$(cat "${KRMV_STATE:-$HOME/.local/state/krmv-setup}/phone-dir" 2>/dev/null)"; MP="${MP:-$HOME/Phone}"
FLAG="$STATE/phone-automount-off"
USBSYS="${KRMV_USB_SYS:-/sys/bus/usb/devices}"
LOG="$STATE/phone-mount.log"
GEN_EXPECT=""
mkdir -p "$STATE"
log()  { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
note() { notify-send -i phone "Phone" "$1" 2>/dev/null; echo "$1"; log "$1"; }
mounted() { grep -qs " $MP " "${KRMV_MOUNTS:-/proc/mounts}" 2>/dev/null; }          # /proc/mounts also lists a dead mount left by a pulled-out phone
# "is the phone really still there?" WITHOUT touching ~/Phone (every access is a request to the phone, which answers one at a time
# and would queue up with yazi): mounted + jmtpfs still running + the file-transfer USB interface still present
healthy() { mounted && pgrep -x "${KRMV_JMTPFS_PROC:-jmtpfs}" >/dev/null 2>&1 && mtp_iface; }
# USB interfaces are read from sysfs (no USB traffic at all): adb = class ff / subclass 42 / protocol 01;
# file transfer = PTP 06/01/01 or Android's MTP ff/ff/00
adb_iface() {
  for i in "$USBSYS"/*:*; do
    [ "$(cat "$i/bInterfaceClass" 2>/dev/null)" = ff ] && [ "$(cat "$i/bInterfaceSubClass" 2>/dev/null)" = 42 ] \
      && [ "$(cat "$i/bInterfaceProtocol" 2>/dev/null)" = 01 ] && return 0
  done
  return 1
}
mtp_iface() {
  for i in "$USBSYS"/*:*; do
    t="$(cat "$i/bInterfaceClass" 2>/dev/null):$(cat "$i/bInterfaceSubClass" 2>/dev/null):$(cat "$i/bInterfaceProtocol" 2>/dev/null)"
    [ "$t" = 06:01:01 ] || [ "$t" = ff:ff:00 ] && return 0
  done
  return 1
}
scrcpy_running() { pgrep -x scrcpy >/dev/null 2>&1; }
# does the adb server list a phone that is ready ("device")?
adb_ready() { adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { f = 1 } END { exit !f }'; }
# wait (at most ~16 s) until adb has finished connecting to the phone: mounting in the middle of that handshake disturbs it
adb_settle() {
  command -v adb >/dev/null 2>&1 || return 0
  w=0; while [ "$w" -lt 8 ]; do adb_ready && return 0; w=$((w + 1)); sleep 2; done
  return 0
}
# if adb lost the phone around a mount or unmount, bring it back (does nothing when adb is fine)
adb_heal() {
  command -v adb >/dev/null 2>&1 || return 0
  sleep 3
  adb_ready && return 0
  log "adb lost the phone: reconnecting it"
  timeout 15 adb reconnect offline >/dev/null 2>&1
  adb_ready && return 0
  timeout 15 adb reconnect >/dev/null 2>&1
  return 0
}
# run adb_heal in the background (without the lock files of this script)
heal_later() { ( exec 7>&- 8>&- 9>&-; adb_heal ) >/dev/null 2>&1 & }
# is there an MTP device right now? The USB device is only opened (by jmtpfs) when sysfs says there is a file-transfer interface.
probe()   { mtp_iface && timeout 10 jmtpfs -l 2>/dev/null | grep -Eq '^[0-9]+, [0-9]+, 0x'; }

GENF="${XDG_RUNTIME_DIR:-/tmp}/krmv-phone-gen"
gen()  { cat "$GENF" 2>/dev/null || echo 0; }
bump() { echo $(( $(gen) + 1 )) > "$GENF"; }        # counts "a USB device was pulled out": a mount that finishes after it is undone

# the ~/Phone folder exists only while a phone is mounted: when nothing is mounted any more, the empty folder goes away
# (a folder directly under /home belongs to root's directory: it cannot be removed, so it stays as an empty folder)
drop_dir() { mounted || { [ -w "$(dirname "$MP")" ] && rmdir "$MP" 2>/dev/null; }; return 0; }

do_umount() {
  had_adb=0; adb_iface && had_adb=1
  umount_phone
  [ "$had_adb" = 1 ] && heal_later
  return 0
}

umount_phone() {
  if ! mounted; then log "umount: nothing mounted"; drop_dir; return 0; fi
  out="$(timeout 15 fusermount -u "$MP" 2>&1 || timeout 15 fusermount3 -u "$MP" 2>&1)" && { log "unmounted"; drop_dir; return 0; }
  log "umount failed: $out - trying a lazy unmount"
  timeout 15 fusermount -uz "$MP" 2>/dev/null || timeout 15 fusermount3 -uz "$MP" 2>/dev/null || timeout 15 umount -l "$MP" 2>/dev/null
  drop_dir
}

# gvfs (installed with many file managers) can hold the phone for itself; jmtpfs then cannot open it
free_phone() {
  pkill -f gvfs-mtp-volume-monitor 2>/dev/null
  pkill -f gvfsd-mtp 2>/dev/null
  sleep 1
}

do_mount() {         # do_mount [quiet]    quiet = say nothing unless it worked (the watcher reports a failure once)
  had_adb=0; adb_iface && had_adb=1
  mount_phone "$@"; rc=$?
  [ "$had_adb" = 1 ] && heal_later
  return $rc
}

mount_phone() {
  command -v jmtpfs >/dev/null 2>&1 || { note "jmtpfs is not installed. Run the setup installer again."; return 1; }
  exec 8>"${XDG_RUNTIME_DIR:-/tmp}/krmv-phone-mount.lock"
  flock -n 8 || { log "another mount is running"; return 0; }
  healthy && { log "already mounted"; return 0; }
  mounted && do_umount                              # a stale mount of a phone that was pulled out
  if ! probe; then
    [ "$1" = quiet ] || note "No phone found. Connect it, unlock it and choose File transfer (MTP)."
    return 1
  fi
  mkdir -p "$MP"
  max=6; [ "$1" = quiet ] && max=1                 # every failed open of a locked phone can reset its USB connection: automatic = one try
  tries=0; told=0
  while [ "$tries" -lt "$max" ]; do
    out="$(timeout 40 jmtpfs "$MP" 2>&1)"; rc=$?
    log "jmtpfs rc=$rc: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"
    if [ "$rc" = 0 ] && mounted; then
      if [ -n "$GEN_EXPECT" ] && [ "$(gen)" != "$GEN_EXPECT" ]; then       # the phone was pulled out meanwhile
        log "a usb device left while mounting - undoing"; do_umount; return 1
      fi
      note "Phone mounted in ~/Phone. Open it with:  yazi ~/Phone"
      return 0
    fi
    case "$out" in
      *"open raw device"*|*busy*|*BUSY*|*"Unable to open"*) free_phone ;;          # gvfs probably holds it
      *ermission*|*ACCESS*) [ "$1" = quiet ] || note "No permission to use the phone. Install libmtp (udev rules), replug the phone."; return 1 ;;
    esac
    if [ "$told" = 0 ] && [ "$1" != quiet ]; then note "Unlock the phone and allow file access (File transfer / MTP)."; told=1; fi
    tries=$((tries + 1)); sleep 3
  done
  [ "$1" = quiet ] || note "Could not open the phone's files. Run  phone-mount.sh diagnose  and send the result."
  return 1
}

# a USB device appeared: for about 40 seconds look (three times, with pauses) for an MTP device. The phone must be unlocked and set
# to File transfer. Nothing is opened until sysfs says there is a file-transfer interface, and there are at most 3 attempts.
auto_try() {
  [ -e "$FLAG" ] && return 0
  exec 7>"${XDG_RUNTIME_DIR:-/tmp}/krmv-phone-try.lock"
  flock -n 7 || return 0                            # one waiting loop is enough, more events just join it
  seen=0
  for d in ${KRMV_DELAYS:-2 12 25}; do
    sleep "$d"
    [ -e "$FLAG" ] && return 0
    healthy && return 0
    probe || continue
    seen=1
    if scrcpy_running; then
      log "scrcpy is running: not mounting by itself (Settings > System > Phone > Mount now does it on request)"
      return 0
    fi
    adb_iface && adb_settle
    GEN_EXPECT="$(gen)"
    do_mount quiet && return 0
  done
  if [ "$seen" = 1 ]; then note "A phone is connected, but its files are locked. Unlock it and choose File transfer (MTP)."
  else log "usb device added, but it never showed up as an MTP device"; fi
}

reap() {
  if mounted; then
    healthy || { log "the phone is gone: cleaning up"; do_umount; note "Phone disconnected."; }
  else
    drop_dir
  fi
}

watch() {
  exec 9>"${XDG_RUNTIME_DIR:-/tmp}/krmv-phone-watch.lock"
  flock -n 9 || exit 0
  log "watcher started"
  mounted || rmdir "$MP" 2>/dev/null
  [ -e "$FLAG" ] || auto_try &                                       # a phone that is already plugged in at login
  # Reaper: every 3 seconds, without touching ~/Phone at all (only /proc/mounts, the process list and sysfs): when the phone is gone
  # (pulled out, or switched to charge-only) unmount the dead mount and remove the empty ~/Phone folder. This does not depend on
  # udev events arriving, so a missed event can never leave the folder behind.
  ( exec 9>&-; while sleep 3; do reap; done ) &
  reaper=$!
  trap 'kill "$reaper" 2>/dev/null' EXIT INT TERM
  action=""; devtype=""
  udevadm monitor --udev --subsystem-match=usb --property 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      ACTION=*)  action="${line#ACTION=}" ;;
      DEVTYPE=*) devtype="${line#DEVTYPE=}" ;;
      "")
        if [ ! -e "$FLAG" ]; then
          if [ "$action" = add ] && { [ "$devtype" = usb_device ] || [ "$devtype" = usb_interface ]; }; then
            log "usb $devtype added"
            auto_try &
          elif [ "$action" = remove ] && [ "$devtype" = usb_device ]; then
            bump
            ( sleep 1
              if mounted; then healthy || { do_umount; note "Phone disconnected."; }
              else drop_dir; fi ) &
          fi
        fi
        action=""; devtype="" ;;
    esac
  done
}

diagnose() {
  out="$STATE/phone-diagnose.txt"
  {
    echo "== jmtpfs ==";  command -v jmtpfs || echo "NOT INSTALLED"
    echo "== jmtpfs -l =="; jmtpfs -l 2>&1
    echo "== mounted? =="; grep " $MP " /proc/mounts 2>&1; ls -ld "$MP" 2>&1; timeout 3 ls "$MP" 2>&1 | head
    echo "== usb devices =="; lsusb 2>&1 | head -20
    echo "== adb interface present? =="; if adb_iface; then echo yes; else echo no; fi
    echo "== file-transfer interface present? =="; if mtp_iface; then echo yes; else echo no; fi
    echo "== scrcpy running? =="; pgrep -x scrcpy >/dev/null 2>&1 && echo yes || echo no
    echo "== adb devices =="; if command -v adb >/dev/null 2>&1; then timeout 10 adb devices 2>&1; else echo "adb not installed"; fi
    echo "== fuse =="; ls -l /dev/fuse 2>&1; command -v fusermount fusermount3
    echo "== libmtp udev rules =="; for r in /usr/lib/udev/rules.d/*mtp*; do [ -e "$r" ] && echo "$r"; done
    echo "== processes that can hold the phone =="; pgrep -a gvfs 2>&1 | head
    echo "== watcher =="; pgrep -af "phone-mount.sh watch" 2>&1
    echo "== automount flag =="; if [ -e "$FLAG" ]; then echo "OFF"; else echo "on"; fi
    echo "== last log lines =="; tail -n 30 "$LOG" 2>&1
  } > "$out" 2>&1
  wl-copy < "$out" 2>/dev/null
  note "Diagnostics saved to $out and copied to the clipboard."
}

case "${1:-status}" in
  watch)  watch ;;
  mount)  do_mount ;;
  umount|unmount) if mounted; then do_umount; mounted && note "Could not unmount: a program is using $MP. Close it and try again." || note "Phone unmounted. You can unplug it."; else note "No phone is mounted."; fi ;;
  toggle) if [ -e "$FLAG" ]; then rm -f "$FLAG"; note "Phones will be mounted automatically."; else : > "$FLAG"; note "Automatic phone mounting is OFF."; fi ;;
  status) if [ -e "$FLAG" ]; then echo off; else echo on; fi ;;
  mountednow) if healthy; then echo yes; else echo no; fi ;;
  state)  a=on; [ -e "$FLAG" ] && a=off; h=no; healthy && h=yes; echo "$a $h $MP" ;;          # for Settings: <auto> <mounted> <folder> in one call
  dirnow) echo "$MP" ;;
  setdir)     # setdir home | system : the phone appears in ~/Phone (home) or in /home/Phone (system, made once with your password)
    case "$2" in system) new=/home/Phone ;; *) new="$HOME/Phone" ;; esac
    [ "$new" = "$MP" ] && exit 0
    if [ "$new" = /home/Phone ] && [ ! -d "$new" ]; then
      pkexec install -d -o "$(id -u)" -g "$(id -g)" -m 755 /home/Phone || { note "Could not create /home/Phone."; exit 1; }
    fi
    mounted && do_umount                                       # first unmount from the old place
    if [ "$new" = "$HOME/Phone" ]; then rm -f "$STATE/phone-dir"; else echo "$new" > "$STATE/phone-dir"; fi
    pkill -f "phone-mount.sh watch" 2>/dev/null                # the watcher reads the folder when it starts
    ( setsid sh "$0" watch >/dev/null 2>&1 & )
    note "The phone will appear in $new."; exit 0 ;;
  diagnose) diagnose ;;
  *) echo "Usage: $0 [watch|mount|umount|toggle|status|diagnose|dirnow|setdir home|system]"; exit 1 ;;
esac
