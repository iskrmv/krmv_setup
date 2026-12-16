#!/bin/sh
# usb-mount.sh - USB sticks and USB disks: mounted in /home/Usb/<name> (one folder per drive), with mount / umount.
#   usb-mount.sh watch              background watcher (conf/autostart.lua). It only mounts by itself when "automatic" is ON
#                                   (OFF by default: Settings > Devices > USB drives)
#   usb-mount.sh mount <dev|all>    mount one drive (/dev/sdb1) or every USB drive that is plugged in
#   usb-mount.sh umount <dev|folder|all>   unmount (safe to unplug afterwards)
#   usb-mount.sh auto on|off        mount by itself when a drive is plugged in
#   usb-mount.sh setdir system|home where you see them: /home/Usb (default) or ~/Usb (a link in your home folder to /home/Usb)
#   usb-mount.sh state              JSON for Settings
#   usb-mount.sh restart            stop the old watcher and start a fresh one
# The mounting itself is done by /usr/local/bin/krmv-usb (root, checked, see that file); install.sh lets you run it without a password.
# Phones are not touched here (they speak MTP: phone-mount.sh). Internal disks are never touched.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
mkdir -p "$STATE"
BASE=/home/Usb
HELPER="${KRMV_USB_HELPER:-/usr/local/bin/krmv-usb}"
AUTO="$STATE/usb-automount-on"
LOG="$STATE/usb-mount.log"
MOUNTS="${KRMV_MOUNTS:-/proc/mounts}"
log()  { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
note() { notify-send -i drive-removable-media "USB drive" "$1" 2>/dev/null; echo "$1"; log "$1"; }
view() { if [ -L "$HOME/Usb" ]; then echo "$HOME/Usb"; else echo "$BASE"; fi; }     # where you look at them

# run the root helper: without a password through the sudo rule that install.sh adds, else with the password dialog
helper() {
  [ -x "$HELPER" ] || { echo "krmv-usb is not installed: run the setup installer again." >&2; return 1; }
  if [ -n "${KRMV_USB_NOSUDO:-}" ]; then "$HELPER" "$@"; return; fi           # tests
  if sudo -n -l "$HELPER" >/dev/null 2>&1; then sudo -n "$HELPER" "$@"; else pkexec "$HELPER" "$@"; fi
}

# every USB drive with a file system: dev <TAB> fstype <TAB> label <TAB> size <TAB> model
drives() {
  lsblk -P -p -o NAME,TYPE,TRAN,FSTYPE,LABEL,SIZE,MODEL,PKNAME 2>/dev/null | awk '
    function v(k,   r) { r = $0; if (!match(r, k "=\"[^\"]*\"")) return ""; r = substr(r, RSTART + length(k) + 2, RLENGTH - length(k) - 3); return r }
    { name = v("NAME"); type = v("TYPE"); tran[name] = v("TRAN"); model[name] = v("MODEL")
      if (type == "part" || type == "disk") { n++; dev[n] = name; ty[n] = type; fs[n] = v("FSTYPE"); lb[n] = v("LABEL"); sz[n] = v("SIZE"); pk[n] = v("PKNAME") } }
    END { for (i = 1; i <= n; i++) {
            t = (ty[i] == "part") ? tran[pk[i]] : tran[dev[i]]
            m = (ty[i] == "part") ? model[pk[i]] : model[dev[i]]
            if (t != "usb" || fs[i] == "" || fs[i] == "swap" || fs[i] == "crypto_LUKS" || fs[i] == "LVM2_member") continue
            printf "%s\t%s\t%s\t%s\t%s\n", dev[i], fs[i], lb[i], sz[i], m } }'
}
# where a device is mounted now (empty = not mounted)
where() { awk -v d="$1" '$1 == d { gsub(/\\040/, " ", $2); print $2; exit }' "$MOUNTS"; }
# a folder name from the label (or the model), only letters, digits, space . _ -  and not used by another drive
folder_for() {
  name="$(printf '%s' "${2:-${3:-USB}}" | tr -c 'A-Za-z0-9 ._\n-' '_' | sed 's/^[ ._-]*//' | cut -c1-40)"
  [ -n "$name" ] || name=USB
  f="$BASE/$name"; i=2
  while grep -q " $(printf '%s' "$f" | sed 's/ /\\\\040/g') " "$MOUNTS" 2>/dev/null; do f="$BASE/$name-$i"; i=$((i + 1)); done
  echo "$f"
}

mount_one() {        # mount_one <dev> [quiet]
  line="$(drives | awk -F'\t' -v d="$1" '$1 == d')"
  [ -n "$line" ] || { [ "$2" = quiet ] || note "$1 is not a USB drive with files on it."; return 1; }
  w="$(where "$1")"; [ -n "$w" ] && { [ "$2" = quiet ] || note "Already mounted in $w"; return 0; }
  fs="$(printf '%s' "$line" | cut -f2)"; label="$(printf '%s' "$line" | cut -f3)"; model="$(printf '%s' "$line" | cut -f5)"
  f="$(folder_for "$1" "$label" "$model")"
  if out="$(helper mount "$1" "$f" 2>&1)"; then
    shown="$(view)/${f#"$BASE"/}"
    note "${label:-USB drive} is in $shown"
    return 0
  fi
  log "mount $1 ($fs) failed: $out"
  case "$out" in
    *"unknown or no file system"*) note "${label:-$1}: this file system ($fs) cannot be opened." ;;
    *) note "Could not mount ${label:-$1}: $(printf '%s' "$out" | tail -n1 | sed 's/^krmv-usb: //')" ;;
  esac
  return 1
}

umount_one() {       # umount_one <dev or folder>
  case "$1" in /dev/*) f="$(where "$1")" ;; "$HOME/Usb"/*) f="$BASE/${1#"$HOME/Usb"/}" ;; *) f="$1" ;; esac
  [ -n "$f" ] || { note "$1 is not mounted."; return 0; }
  if out="$(helper umount "$f" 2>&1)"; then note "$(basename "$f") can be unplugged now."; return 0; fi
  note "Could not unmount $(basename "$f"): $(printf '%s' "$out" | tail -n1 | sed 's/^krmv-usb: //'). Close the programs that use it."
  return 1
}

mounted_here() { awk -v b="$BASE/" 'index($2, b) == 1 { gsub(/\\040/, " ", $2); print $1 "\t" $2 }' "$MOUNTS"; }

# a drive that was pulled out without unmounting: clean up its mount and folder
reap() {
  mounted_here | while IFS="$(printf '\t')" read -r dev folder; do
    [ -b "$dev" ] && continue
    log "$dev is gone: cleaning up $folder"
    helper umount "$folder" >/dev/null 2>&1
  done
}

watch() {
  exec 9>"${XDG_RUNTIME_DIR:-/tmp}/krmv-usb-watch.lock"
  flock -n 9 || exit 0
  trap 'exit 0' INT TERM HUP
  log "watcher started (automatic: $([ -e "$AUTO" ] && echo on || echo off))"
  if [ -e "$AUTO" ]; then ( exec 9>&-; sleep 3; drives | cut -f1 | while read -r d; do mount_one "$d" quiet; done ) & fi
  while :; do
    act=""; dev=""; bus=""; usage=""
    udevadm monitor --udev --subsystem-match=block --property 2>/dev/null 9>&- | while IFS= read -r line; do
      case "$line" in
        ACTION=*) act="${line#ACTION=}" ;;
        DEVNAME=*) dev="${line#DEVNAME=}" ;;
        ID_BUS=*) bus="${line#ID_BUS=}" ;;
        ID_FS_USAGE=*) usage="${line#ID_FS_USAGE=}" ;;
        "")
          if [ "$act" = add ] && [ "$bus" = usb ] && [ "$usage" = filesystem ] && [ -e "$AUTO" ]; then
            log "added $dev"
            ( exec 9>&-; sleep 1; mount_one "$dev" quiet ) &
          elif [ "$act" = remove ] && [ -n "$dev" ]; then
            ( exec 9>&-; sleep 1; reap ) &
          fi
          act=""; dev=""; bus=""; usage="" ;;
      esac
    done
    log "udevadm monitor ended: starting it again"
    sleep 2
  done
}

state() {
  auto=false; [ -e "$AUTO" ] && auto=true
  dir=system; [ -L "$HOME/Usb" ] && dir=home
  helper_ok=false; [ -x "$HELPER" ] && helper_ok=true
  drives | while IFS="$(printf '\t')" read -r dev fs label size model; do
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$dev" "$fs" "$label" "$size" "$model" "$(where "$dev")"
  done | jq -R -s -c --argjson auto "$auto" --arg dir "$dir" --argjson helper "$helper_ok" --arg view "$(view)" --arg base "$BASE" '
    { auto: $auto, dir: $dir, helper: $helper,
      drives: (split("\n") | map(select(length > 0) | split("\t")
               | { dev: .[0], fs: .[1], label: .[2], size: .[3], model: .[4],
                   folder: (if .[5] != "" then ($view + "/" + (.[5] | ltrimstr($base + "/"))) else "" end), mounted: (.[5] != "") })) }'
}

restart() {
  pkill -f "usb-mount.sh watch" 2>/dev/null
  pkill -f "udevadm monitor --udev --subsystem-match=block --property" 2>/dev/null
  sleep 1
  pkill -9 -f "usb-mount.sh watch" 2>/dev/null
  ( setsid sh "$0" watch >/dev/null 2>&1 < /dev/null 9>&- & )
}

case "${1:-state}" in
  watch)   watch ;;
  mount)   if [ "${2:-all}" = all ]; then n=0; for d in $(drives | cut -f1); do mount_one "$d" && n=$((n + 1)); done
             [ "$n" = 0 ] && [ -z "$(drives)" ] && note "No USB drive found. Plug one in."
           else mount_one "$2"; fi ;;
  umount|unmount)
           if [ "${2:-all}" = all ]; then mounted_here | cut -f2 | while IFS= read -r f; do umount_one "$f"; done
           else umount_one "$2"; fi ;;
  auto)    if [ "$2" = on ]; then : > "$AUTO"; note "USB drives are mounted by themselves now."
           else rm -f "$AUTO"; note "USB drives are only mounted when you ask (Settings > Devices)."; fi ;;
  setdir)  if [ "$2" = home ]; then
             if [ -e "$HOME/Usb" ] && [ ! -L "$HOME/Usb" ]; then
               rmdir "$HOME/Usb" 2>/dev/null || { note "$HOME/Usb already exists and is not empty. Move it away first."; exit 1; }
             fi
             ln -sfn "$BASE" "$HOME/Usb"; note "USB drives appear in ~/Usb."
           else
             [ -L "$HOME/Usb" ] && rm -f "$HOME/Usb"; note "USB drives appear in /home/Usb."
           fi ;;
  state)   state ;;
  restart) restart ;;
  *) echo "Usage: $0 watch | mount <dev|all> | umount <dev|folder|all> | auto on|off | setdir system|home | state | restart"; exit 1 ;;
esac
