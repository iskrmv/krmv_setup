#!/bin/sh
# Phone (MTP) automount: plug a phone in, unlock it and choose "File transfer" - it appears in /home/Phone/<phone name>, ready for yazi.
# Several phones (or tablets, players) at once work: each one gets its own folder, e.g. /home/Phone/Samsung Galaxy S21/Internal storage
#   phone-mount.sh watch      the background watcher (started at login by conf/autostart.lua)
#   phone-mount.sh mount      mount every phone that is plugged in      phone-mount.sh umount [folder]   unmount one / all (safe to unplug)
#   phone-mount.sh toggle     switch the automatic mounting on / off   phone-mount.sh status     on | off
#   phone-mount.sh list       JSON of the mounted phones (for Settings; never touches the phones)
#   phone-mount.sh diagnose   collect everything needed to find out why it does not work (copied to the clipboard)
#   phone-mount.sh setdir system|home   the folder: /home/Phone (default) or ~/Phone. Works at once, nothing to restart.
#   phone-mount.sh restart    stop every old watcher (also its udevadm) and start a fresh one (install.sh does this after an update)
# adb and the file mount share one USB cable, and they are kept from disturbing each other automatically (nothing to switch):
#   - the automatic mount waits until adb has finished connecting, never starts while scrcpy is running,
#     and tries a phone only 3 times (a failed open of a locked phone can reset its USB connection, which cuts adb);
#   - when a phone has adb and anything was mounted or unmounted, adb is checked a few seconds later and reconnected if it lost the phone.
# USB sticks are NOT touched (usb-mount.sh does those): only devices with a file-transfer (MTP / PTP) interface.
# Phones are found in sysfs (no USB traffic) and each one is mounted with  jmtpfs -device=<bus>,<dev> <folder>.
# Every program started here gets this script's lock files closed (they used to keep an old watcher "running", so a new one quit silently).
# Log: ~/.local/state/krmv-setup/phone-mount.log
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
FLAG="$STATE/phone-automount-off"
USBSYS="${KRMV_USB_SYS:-/sys/bus/usb/devices}"
MOUNTS="${KRMV_MOUNTS:-/proc/mounts}"
LOG="$STATE/phone-mount.log"
REG="$STATE/phones.tsv"                    # folder <TAB> bus <TAB> dev <TAB> sysfs dir <TAB> name   (one line per mounted phone)
RUN="${XDG_RUNTIME_DIR:-/tmp}"
TAB="$(printf '\t')"
mkdir -p "$STATE"
# Where phones appear: /home/Phone (default, made by install.sh) or ~/Phone (Settings > Devices > Phone, saved in phone-dir).
# Read again before every mount, so a new choice works at once.
load_mp() { MP="$(cat "$STATE/phone-dir" 2>/dev/null)"; MP="${MP:-/home/Phone}"; }
load_mp
log()  { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
note() { notify-send -i phone "Phone" "$1" 2>/dev/null; echo "$1"; log "$1"; }

# ---------------------------------------------------------------- what is plugged in (sysfs only: no USB traffic at all)
# file transfer = PTP 06/01/01, or Android's MTP ff/ff/00 (its interface is named "MTP"); adb = ff/42/01
iface_kind() {     # iface_kind <interface dir>  -> mtp | adb | ""
  t="$(cat "$1/bInterfaceClass" 2>/dev/null):$(cat "$1/bInterfaceSubClass" 2>/dev/null):$(cat "$1/bInterfaceProtocol" 2>/dev/null)"
  case "$t" in
    06:01:01) echo mtp ;;
    ff:42:01) echo adb ;;
    ff:ff:00) n="$(cat "$1/interface" 2>/dev/null)"; case "$n" in ''|*MTP*|*mtp*) echo mtp ;; esac ;;
  esac
}
# every phone that offers its files now: sysfs dir <TAB> bus <TAB> dev <TAB> name
phones_now() {
  for d in "$USBSYS"/*; do
    case "${d##*/}" in *:*|usb*) continue ;; esac
    has=0
    for i in "$d"/"${d##*/}":*; do [ -d "$i" ] && [ "$(iface_kind "$i")" = mtp ] && { has=1; break; }; done
    [ "$has" = 1 ] || continue
    bus="$(cat "$d/busnum" 2>/dev/null)"; dev="$(cat "$d/devnum" 2>/dev/null)"
    [ -n "$bus" ] && [ -n "$dev" ] || continue
    name="$(printf '%s %s' "$(cat "$d/manufacturer" 2>/dev/null)" "$(cat "$d/product" 2>/dev/null)" | tr -c 'A-Za-z0-9 ._\n-' ' ' | tr -s ' ' | sed 's/^ //; s/ $//' | cut -c1-40)"
    printf '%s\t%s\t%s\t%s\n' "$d" "$bus" "$dev" "${name:-Phone}"
  done
}
adb_iface() { for i in "$USBSYS"/*:*; do [ "$(iface_kind "$i")" = adb ] && return 0; done; return 1; }
scrcpy_running() { pgrep -x scrcpy >/dev/null 2>&1; }
adb_ready() { adb devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { f = 1 } END { exit !f }'; }
# wait (at most ~16 s) until adb has finished connecting: mounting in the middle of that handshake disturbs it
adb_settle() {
  command -v adb >/dev/null 2>&1 || return 0
  w=0; while [ "$w" -lt 8 ]; do adb_ready && return 0; w=$((w + 1)); sleep 2; done
  return 0
}
# if adb lost a phone around a mount or unmount, bring it back (does nothing when adb is fine)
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
heal_later() { ( exec 7>&- 8>&- 9>&-; adb_heal ) >/dev/null 2>&1 & }

# ---------------------------------------------------------------- mounts (never touches the folders themselves: the phone is slow)
is_mounted() { awk -v f="$1" '{ gsub(/\\040/, " ", $2) } $2 == f { m = 1 } END { exit !m }' "$MOUNTS" 2>/dev/null; }
# every jmtpfs mount (also a dead one left by a pulled-out phone, and one in a folder chosen before)
phone_mounts() { awk '$1 ~ /jmtpfs/ || $3 ~ /jmtpfs/ { gsub(/\\040/, " ", $2); print $2 }' "$MOUNTS" 2>/dev/null; }
mounted() { [ -n "$(phone_mounts)" ]; }
# is the phone in this folder really still there? mounted + its jmtpfs still running + the same USB device still plugged in
healthy() {
  f="$1"
  is_mounted "$f" || return 1
  pgrep -af "${KRMV_JMTPFS_PROC:-jmtpfs}" 2>/dev/null | grep -qF -- "$f" || return 1
  line="$(awk -F'\t' -v f="$f" '$1 == f' "$REG" 2>/dev/null | head -n1)"
  [ -n "$line" ] || return 0                       # mounted by hand / by an old version: trust jmtpfs
  sd="$(printf '%s' "$line" | cut -f4)"; dev="$(printf '%s' "$line" | cut -f3)"
  [ -d "$sd" ] && [ "$(cat "$sd/devnum" 2>/dev/null)" = "$dev" ]
}
reg_del() { [ -f "$REG" ] && { awk -F'\t' -v f="$1" '$1 != f' "$REG" > "$REG.tmp"; mv "$REG.tmp" "$REG"; }; return 0; }
# is this USB device (bus/dev) mounted and fine already?
dev_done() { awk -F'\t' -v b="$1" -v d="$2" '$2 == b && $3 == d { print $1 }' "$REG" 2>/dev/null | while IFS= read -r f; do healthy "$f" && echo yes; done | grep -q yes; }

# ~/Phone goes away when no phone is mounted any more; /home/Phone stays (its parent belongs to root). Empty phone folders always go.
drop_dirs() {
  for d in "$MP"/*/; do d="${d%/}"; [ -d "$d" ] && ! is_mounted "$d" && rmdir "$d" 2>/dev/null; done
  mounted || { [ -w "$(dirname "$MP")" ] && rmdir "$MP" 2>/dev/null; }
  return 0
}

umount_one() {     # umount_one <folder>
  f="$1"
  if is_mounted "$f"; then
    out="$(timeout 15 fusermount -u "$f" 2>&1 || timeout 15 fusermount3 -u "$f" 2>&1)" || {
      log "umount $f failed: $out - trying a lazy unmount"
      timeout 15 fusermount -uz "$f" 2>/dev/null || timeout 15 fusermount3 -uz "$f" 2>/dev/null || timeout 15 umount -l "$f" 2>/dev/null
    }
  fi
  is_mounted "$f" && return 1
  reg_del "$f"; log "unmounted $f"
  [ "$f" != "$MP" ] && rmdir "$f" 2>/dev/null
  return 0
}
do_umount() {      # do_umount [folder]   (no folder = every phone)
  had_adb=0; adb_iface && had_adb=1
  rc=0
  if [ -n "$1" ]; then umount_one "$1" || rc=1
  else for f in $(phone_mounts | tr ' ' '\001'); do umount_one "$(printf '%s' "$f" | tr '\001' ' ')" || rc=1; done; fi
  drop_dirs
  [ "$had_adb" = 1 ] && heal_later
  return $rc
}

# gvfs (installed with many file managers) can hold a phone for itself; jmtpfs then cannot open it
free_phone() { pkill -f gvfs-mtp-volume-monitor 2>/dev/null; pkill -f gvfsd-mtp 2>/dev/null; sleep 1; }

# the base folder must exist and be yours. /home/Phone is made by install.sh (or here with one password dialog when you click
# Mount now); the automatic mount never asks for a password: then it uses ~/Phone this time and says so.
ensure_base() {
  [ -d "$MP" ] && [ -w "$MP" ] && return 0
  mkdir -p "$MP" 2>/dev/null && [ -w "$MP" ] && return 0
  if [ "$1" != quiet ] && command -v pkexec >/dev/null 2>&1 \
     && pkexec install -d -o "$(id -u)" -g "$(id -g)" -m 755 "$MP" 2>/dev/null; then return 0; fi
  old="$MP"; MP="$HOME/Phone"; mkdir -p "$MP"
  note "$old could not be made (it needs your password once). Using $MP this time. Fix: Settings > Devices > Phone > Mount now."
  return 0
}
# a free folder for a phone: /home/Phone/<name>, or <name> 2, <name> 3 ... when two phones have the same name
folder_for() {
  f="$MP/$1"; i=2
  while is_mounted "$f" || awk -F'\t' -v f="$f" '$1 == f { x = 1 } END { exit !x }' "$REG" 2>/dev/null; do f="$MP/$1 $i"; i=$((i + 1)); done
  echo "$f"
}

# mount_dev <sysdir> <bus> <dev> <name> [quiet]
mount_dev() {
  sd="$1"; bus="$2"; dev="$3"; name="$4"; quiet="$5"
  f="$(folder_for "$name")"
  mkdir -p "$f" 2>/dev/null || { log "cannot make $f"; return 1; }
  max=4; [ "$quiet" = quiet ] && max=1             # every failed open of a locked phone can reset its USB connection
  tries=0; told=0
  while [ "$tries" -lt "$max" ]; do
    out="$(timeout 40 jmtpfs "-device=$bus,$dev" "$f" 2>&1 7>&- 8>&- 9>&-)"; rc=$?
    log "jmtpfs $name ($bus,$dev) rc=$rc: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-300)"
    if [ "$rc" = 0 ] && is_mounted "$f"; then
      if [ ! -d "$sd" ] || [ "$(cat "$sd/devnum" 2>/dev/null)" != "$dev" ]; then      # pulled out while mounting
        log "$name left while mounting - undoing"; umount_one "$f"; return 1
      fi
      printf '%s\t%s\t%s\t%s\t%s\n' "$f" "$bus" "$dev" "$sd" "$name" >> "$REG"
      note "$name is in $f"
      return 0
    fi
    case "$out" in
      *"open raw device"*|*busy*|*BUSY*|*"Unable to open"*) free_phone ;;
      *ermission*|*ACCESS*) rmdir "$f" 2>/dev/null; [ "$quiet" = quiet ] || note "No permission to use $name. Install libmtp (udev rules), replug it."; return 1 ;;
    esac
    if [ "$told" = 0 ] && [ "$quiet" != quiet ]; then note "Unlock $name and allow file access (File transfer / MTP)."; told=1; fi
    tries=$((tries + 1)); [ "$tries" -lt "$max" ] && sleep 3
  done
  rmdir "$f" 2>/dev/null
  return 1
}

# mount_all [quiet]: every phone that is plugged in and not mounted yet. Prints how many are still waiting (locked phones).
mount_all() {
  load_mp
  command -v jmtpfs >/dev/null 2>&1 || { note "jmtpfs is not installed. Run the setup installer again."; return 1; }
  exec 8>"$RUN/krmv-phone-mount.lock"
  flock -w 60 8 || { log "another mount is still running"; return 0; }
  # dead mounts first (a phone pulled out without unmounting), and an old-style mount right in the base folder
  for f in $(phone_mounts | tr ' ' '\001'); do f="$(printf '%s' "$f" | tr '\001' ' ')"; healthy "$f" && [ "$f" != "$MP" ] || umount_one "$f"; done
  list="$(phones_now)"
  if [ -z "$list" ]; then
    [ "$1" = quiet ] || note "No phone found. Connect it, unlock it and choose File transfer (MTP)."
    return 1
  fi
  ensure_base "$1"
  had_adb=0; adb_iface && had_adb=1
  waiting=0; okn=0
  printf '%s\n' "$list" > "$RUN/krmv-phone-list.$$"
  while IFS="$TAB" read -r sd bus dev name; do
    dev_done "$bus" "$dev" && continue
    if mount_dev "$sd" "$bus" "$dev" "$name" "$1" 8>&-; then okn=$((okn + 1)); else waiting=$((waiting + 1)); fi
  done < "$RUN/krmv-phone-list.$$"
  rm -f "$RUN/krmv-phone-list.$$"
  [ "$had_adb" = 1 ] && heal_later
  if [ "$waiting" -gt 0 ] && [ "$1" != quiet ]; then note "Could not open the files of $waiting phone(s). Unlock them and choose File transfer, or run  phone-mount.sh diagnose."; fi
  echo "$waiting" > "$RUN/krmv-phone-waiting"
  [ "$waiting" = 0 ]
}

# a USB device appeared: for about 40 seconds look (three times, with pauses) for phones that are not mounted yet. A phone must be
# unlocked and set to File transfer. Nothing is opened until sysfs says it offers its files, and every phone gets at most 3 attempts.
auto_try() {
  [ -e "$FLAG" ] && return 0
  exec 7>"$RUN/krmv-phone-try.lock"
  flock -n 7 || return 0                            # one waiting loop is enough, more events just join it
  for d in ${KRMV_DELAYS:-2 12 25}; do
    sleep "$d"
    [ -e "$FLAG" ] && return 0
    todo=0
    for x in $(phones_now | cut -f2,3 | tr '\t' ','); do dev_done "${x%,*}" "${x#*,}" || todo=1; done
    [ "$todo" = 1 ] || return 0
    if scrcpy_running; then
      log "scrcpy is running: not mounting by itself (Settings > Devices > Phone > Mount now does it on request)"
      return 0
    fi
    adb_iface && adb_settle
    mount_all quiet 7>&- && return 0
  done
  note "A phone is connected, but its files are locked. Unlock it and choose File transfer (MTP)."
}

# a phone that is gone (pulled out, or switched to charge-only): unmount it and remove its folder
reap() {
  load_mp
  for f in $(phone_mounts | tr ' ' '\001'); do
    f="$(printf '%s' "$f" | tr '\001' ' ')"
    healthy "$f" && continue
    n="$(awk -F'\t' -v f="$f" '$1 == f { print $5 }' "$REG" 2>/dev/null)"
    log "the phone in $f is gone: cleaning up"
    do_umount "$f"; note "${n:-Phone} disconnected."
  done
  # registry lines of phones that are not mounted any more
  [ -s "$REG" ] && while IFS="$TAB" read -r f _; do is_mounted "$f" || reg_del "$f"; done < "$REG"
  drop_dirs
}

watch() {
  exec 9>"$RUN/krmv-phone-watch.lock"
  flock -n 9 || exit 0
  echo "$$" > "$RUN/krmv-phone-watch.pid"
  log "watcher started (folder $MP)"
  reap
  [ -e "$FLAG" ] || ( exec 9>&-; auto_try ) &                       # phones that are already plugged in at login
  # Reaper: every 3 seconds, without touching the phone folders (only /proc/mounts, the process list and sysfs).
  # It does not depend on udev events, so a missed event can never leave a dead mount or a folder behind.
  ( exec 9>&-; while sleep 3; do reap; done ) &
  reaper=$!
  # (a trap that does not exit kept an old watcher alive when it was told to stop: it must exit)
  trap 'kill "$reaper" 2>/dev/null' EXIT
  trap 'kill "$reaper" 2>/dev/null; exit 0' INT TERM HUP
  action=""; devtype=""
  # udevadm is started again if it ever ends (systemd-udevd restarted by an update): the watcher never dies quietly
  while :; do
  udevadm monitor --udev --subsystem-match=usb --property 2>/dev/null 9>&- | while IFS= read -r line; do
    case "$line" in
      ACTION=*)  action="${line#ACTION=}" ;;
      DEVTYPE=*) devtype="${line#DEVTYPE=}" ;;
      "")
        if [ "$action" = add ] && { [ "$devtype" = usb_device ] || [ "$devtype" = usb_interface ]; } && [ ! -e "$FLAG" ]; then
          log "usb $devtype added"
          ( exec 9>&-; auto_try ) &
        elif [ "$action" = remove ] && [ "$devtype" = usb_device ]; then
          ( exec 9>&-; sleep 1; reap ) &
        fi
        action=""; devtype="" ;;
    esac
  done
  log "udevadm monitor ended: starting it again"
  sleep 2
  done
}

# stop every watcher of this script (also the udevadm it started) and start one fresh
restart() {
  pkill -f "phone-mount.sh watch" 2>/dev/null
  pkill -f "udevadm monitor --udev --subsystem-match=usb --property" 2>/dev/null
  sleep 1
  pkill -9 -f "phone-mount.sh watch" 2>/dev/null                  # anything that did not listen
  rm -f "$RUN/krmv-phone-watch.pid"
  sleep 0.3
  ( setsid sh "$0" watch >/dev/null 2>&1 < /dev/null 7>&- 8>&- 9>&- & )
}

# the mounted phones as JSON (from the list this script keeps + /proc/mounts: no request to any phone)
list_json() {
  phone_mounts | while IFS= read -r f; do
    n="$(awk -F'\t' -v f="$f" '$1 == f { print $5 }' "$REG" 2>/dev/null)"
    printf '%s\t%s\n' "${n:-${f##*/}}" "$f"
  done | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | { name: .[0], folder: .[1] })'
}

diagnose() {
  out="$STATE/phone-diagnose.txt"
  {
    echo "== jmtpfs ==";  command -v jmtpfs || echo "NOT INSTALLED"
    echo "== phones that offer their files (sysfs) =="; phones_now
    echo "== jmtpfs -l =="; timeout 10 jmtpfs -l 2>&1
    echo "== phone mounts =="; grep jmtpfs "$MOUNTS" 2>&1; echo "-- list:"; cat "$REG" 2>&1
    echo "== folder =="; ls -ld "$MP" 2>&1
    echo "== usb devices =="; lsusb 2>&1 | head -20
    echo "== adb interface present? =="; if adb_iface; then echo yes; else echo no; fi
    echo "== scrcpy running? =="; pgrep -x scrcpy >/dev/null 2>&1 && echo yes || echo no
    echo "== adb devices =="; if command -v adb >/dev/null 2>&1; then timeout 10 adb devices 2>&1; else echo "adb not installed"; fi
    echo "== fuse =="; ls -l /dev/fuse 2>&1; command -v fusermount fusermount3
    echo "== libmtp udev rules =="; for r in /usr/lib/udev/rules.d/*mtp*; do [ -e "$r" ] && echo "$r"; done
    echo "== processes that can hold the phone =="; pgrep -a gvfs 2>&1 | head
    echo "== watcher =="; pgrep -af "phone-mount.sh watch" 2>&1
    echo "== automount flag =="; if [ -e "$FLAG" ]; then echo "OFF"; else echo "on"; fi
    echo "== last log lines =="; tail -n 40 "$LOG" 2>&1
  } > "$out" 2>&1
  wl-copy < "$out" 2>/dev/null
  note "Diagnostics saved to $out and copied to the clipboard."
}

case "${1:-status}" in
  watch)  watch ;;
  mount)  mount_all ;;
  umount|unmount)
    if mounted; then
      if do_umount "$2"; then note "Unmounted. You can unplug it now."
      else note "Could not unmount: a program is still using it. Close it and try again."; fi
    else note "No phone is mounted."; fi ;;
  toggle) if [ -e "$FLAG" ]; then rm -f "$FLAG"; note "Phones will be mounted automatically."; else : > "$FLAG"; note "Automatic phone mounting is OFF."; fi ;;
  status) if [ -e "$FLAG" ]; then echo off; else echo on; fi ;;
  mountednow) h=no; for f in $(phone_mounts | tr ' ' '\001'); do healthy "$(printf '%s' "$f" | tr '\001' ' ')" && h=yes; done; echo "$h" ;;
  state)  a=on; [ -e "$FLAG" ] && a=off; h="$(sh "$0" mountednow)"; echo "$a $h $MP" ;;     # for Settings: <auto> <mounted> <folder>
  list)   list_json ;;
  dirnow) echo "$MP" ;;
  setdir)     # setdir system | home : /home/Phone (default) or ~/Phone. The watcher reads it before every mount: nothing to restart.
    case "$2" in home) new="$HOME/Phone" ;; *) new=/home/Phone ;; esac
    if [ "$new" = /home/Phone ] && [ ! -d "$new" ]; then
      pkexec install -d -o "$(id -u)" -g "$(id -g)" -m 755 /home/Phone || { note "Could not make /home/Phone."; exit 1; }
    fi
    was=0; mounted && { was=1; do_umount; }                  # unmount from the old place first
    echo "$new" > "$STATE/phone-dir"
    MP="$new"
    note "Phones will appear in $new."
    [ "$was" = 1 ] && mount_all quiet
    exit 0 ;;
  restart) restart ;;
  diagnose) diagnose ;;
  *) echo "Usage: $0 [watch|mount|umount [folder]|toggle|status|list|diagnose|dirnow|setdir system|home|restart]"; exit 1 ;;
esac
