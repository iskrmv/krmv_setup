#!/bin/sh
# display.sh - the backend of Settings > Display (and of the Fn display key, through display-mode.sh).
#
#   display.sh json             every screen (also the ones that are switched off) as JSON, for the Settings app
#   display.sh records          the same as lines of monitors.tsv (what is on now + what you saved)
#   display.sh apply "<lines>"  try a whole layout NOW without saving it (the old one is kept for "revert")
#   display.sh keep             save what was tried (monitors.tsv, read by conf/display.lua at every login)
#   display.sh revert           go back to the layout from before "apply"
#   display.sh reset            try every screen at its preferred mode, scale 1, side by side ("keep" then forgets your settings)
#   display.sh mode <internal|mirror|extend|external>   apply + save at once (used by display-mode.sh, the Fn display key)
#   display.sh menu             opens Settings > Display
#
# monitors.tsv: one line per screen, columns separated by a TAB:
#   name  mode  position  scale  transform  mirror  enabled  vrr  bitdepth  cm
#   eDP-1 1920x1080@144.00  0x0  1.25  0  (empty)  1  (empty = Hyprland's default)  8  (empty = srgb)
# Older files have only the first six columns; they still work.
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
FILE="$STATE/monitors.tsv"
PREV="$STATE/monitors.prev.tsv"           # the layout before "apply" (for revert)
TRY="$STATE/monitors.try.tsv"             # the layout being tried (for keep)
mkdir -p "$STATE"
INTERNAL_RE='^(eDP|LVDS|DSI)'

live_json() { hyprctl monitors all -j 2>/dev/null; }

# ---- json: the live state merged with what was saved (vrr / colour settings cannot be read back from Hyprland exactly)
json() {
  live="$(live_json)"; [ -n "$live" ] || live='[]'
  saved="$(cat "$FILE" 2>/dev/null)"
  printf '%s' "$live" | jq -c --arg saved "$saved" --arg ire "$INTERNAL_RE" '
    ($saved | split("\n") | map(select(length > 0) | split("\t")) | map({ key: .[0], value: . }) | from_entries) as $sv
    | . as $all
    | [ .[] | . as $m | ($sv[$m.name] // []) as $s
        | ([ ($m.availableModes // [])[] | sub("Hz$"; "") ] | reduce .[] as $x ([]; if index($x) then . else . + [$x] end)) as $modes
        | (if ($m.disabled // false) or ($m.width // 0) == 0
             then (($s[1] // "") | select(test("^[0-9]+x[0-9]+@")) ) // ($modes[0] // "1920x1080@60.00")
             else "\($m.width)x\($m.height)@\($m.refreshRate)" end) as $mode
        | ($mode | split("@")) as $mp
        | ($m.mirrorOf // "none" | tostring) as $mo
        | (if $mo == "none" or $mo == "" or $mo == "-1" then ""
           else ([ $all[] | select((.id | tostring) == $mo or .name == $mo) | .name ][0] // "") end) as $mirror
        | (($m.disabled // false) or $mirror != "") as $away          # off or copying another screen: it has no place of its own
        | {
            name: $m.name,
            desc: ([$m.make // "", $m.model // ""] | map(select(. != "")) | join(" ")),
            internal: ($m.name | test($ire)),
            enabled: (($m.disabled // false) | not),
            focused: ($m.focused // false),
            w: ($mp[0] | split("x")[0] | tonumber), h: ($mp[0] | split("x")[1] | tonumber),
            rate: (($mp[1] // "60") | tonumber * 100 | round / 100),
            x: (if $away then (($s[2] // "0x0") | split("x")[0] | tonumber? // 0) else $m.x end),
            y: (if $away then (($s[2] // "0x0") | split("x")[1] | tonumber? // 0) else $m.y end),
            scale: (if ($m.disabled // false) and (($s[3] // "") | test("^[0-9.]+$")) then ($s[3] | tonumber) else ($m.scale // 1) end),
            transform: (if ($m.disabled // false) then (($s[4] // "0") | tonumber? // 0) else ($m.transform // 0) end),
            mirror: $mirror,
            vrr: (($s[7] // "") | tonumber? // null),
            bitdepth: ((($s[8] // "") | tonumber?) // (if (($m.currentFormat // "") | test("2101010")) then 10 else 8 end)),
            cm: (($s[9] // "") | if . != "" then . else (($m.colorManagementPreset // "srgb") | if . == "srgb" then "" else . end) end),
            mmW: ($m.physicalWidth // 0), mmH: ($m.physicalHeight // 0),
            modes: $modes
          } ]' 2>/dev/null || echo '[]'
}

# ---- records: json -> monitors.tsv lines
# rate2: 144 -> "144.00", 59.94 -> "59.94" (the mode string Hyprland expects)
JQDEFS='def rate2: (. * 100 | round) as $r | "\($r / 100 | floor).\($r % 100 | tostring | if length == 1 then "0" + . else . end)";
        def line: [ .name, "\(.w)x\(.h)@\(.rate | rate2)", (if .mirror != "" then "auto" else "\(.x)x\(.y)" end), (.scale | tostring),
                    (.transform | tostring), .mirror, (if .enabled then "1" else "0" end), (if .vrr == null then "" else (.vrr | tostring) end),
                    (.bitdepth | tostring), .cm ] | join("\t");'
records() { json | jq -r "$JQDEFS"' .[] | line'; }

# ---- lines -> one block of Lua (screens that stay on first, the ones switched off last: never all of them)
lua_for() {     # lua_for <file with lines>
  awk -F'\t' -v ire="$INTERNAL_RE" '
    NF >= 2 && $1 != "" {
      n++; name[n] = $1; on[n] = ($7 == "0") ? 0 : 1; line[n] = $0
      if (on[n] && $6 == "") placed++
      if (on[n]) live[$1] = 1
    }
    END {
      if (placed == 0) { print "ERROR: at least one screen must stay on (and not only copy another one)" > "/dev/stderr"; exit 3 }
      for (i = 1; i <= n; i++) {
        if (!on[i]) continue
        split(line[i], f, "\t")
        s = f[4]; if (s == "") s = 1; if (s != "auto") s = s + 0
        pos = f[3]; if (pos == "") pos = "auto"
        mode = f[2]; if (mode == "") mode = "preferred"
        printf "hl.monitor({ output = \"%s\", mode = \"%s\", position = \"%s\", scale = %s, transform = %d", f[1], mode, pos, s, f[5] + 0
        if (f[6] != "" && (f[6] in live)) printf ", mirror = \"%s\"", f[6]
        if (f[8] ~ /^-?[0-9]+$/) printf ", vrr = %d", f[8]
        if (f[9] == "10") printf ", bitdepth = 10"; else printf ", bitdepth = 8"
        if (f[10] ~ /^[a-z0-9]+$/) printf ", cm = \"%s\"", f[10]
        printf " })\n"
      }
      for (i = 1; i <= n; i++) if (!on[i]) printf "hl.monitor({ output = \"%s\", disabled = true })\n", name[i]
    }' "$1"
}

eval_file() {   # eval_file <file with lines>  -> applies them; prints the error (if any) and fails
  lua="$(lua_for "$1" 2>&1)" || { printf '%s\n' "$lua"; return 1; }
  out="$(timeout 8 hyprctl eval "$lua" 2>&1)"
  case "$out" in ok*|OK*|'') return 0 ;; *) printf '%s\n' "$out"; return 1 ;; esac
}

# merge <file with lines>: those screens replace their lines in monitors.tsv (other screens you saved stay)
merge() {
  tmp="$(mktemp)"
  awk -F'\t' 'NR == FNR { if ($1 != "") seen[$1] = 1; next } !($1 in seen)' "$1" "$FILE" > "$tmp" 2>/dev/null
  grep -v '^$' "$1" >> "$tmp"
  mv "$tmp" "$FILE"
  rm -f "$STATE/display-mode.tsv"           # the older Fn-key file: monitors.tsv now holds "switched off" and "mirror" too
}

apply() {       # apply "<lines>"
  records > "$PREV"
  printf '%s\n' "$1" | grep -v '^$' > "$TRY"
  if eval_file "$TRY"; then echo ok; else rm -f "$TRY"; return 1; fi
}

# mode <internal|mirror|extend|external>: the four choices of the Fn display key, built from your saved screens and applied + saved
mode() {
  cur="$(json)"
  n="$(printf '%s' "$cur" | jq 'length')"
  [ "${n:-0}" -ge 2 ] 2>/dev/null || { echo "Only one screen is connected"; return 1; }
  lines="$(printf '%s' "$cur" | jq -r --arg mode "$1" "$JQDEFS"'
    def lw: (if (.transform % 2) == 1 then .h else .w end) / .scale | round;
    def lh: (if (.transform % 2) == 1 then .w else .h end) / .scale | round;
    (map(select(.internal)) | .[0].name) as $i0
    | (if $i0 then $i0 else .[0].name end) as $int
    | (map(select(.name == $int)) | .[0]) as $im
    | map(
        if .name == $int then .enabled = ($mode != "external") | .mirror = "" | (if $mode == "external" then . else .x = 0 | .y = 0 end)
        else .enabled = ($mode != "internal") | .mirror = (if $mode == "mirror" then $int else "" end)
        end)
    # extend: a screen that has no place of its own next to the laptop screen goes to its right
    | (if $mode == "extend" then
         . as $all | reduce range(0; length) as $k ($all;
           if .[$k].name == $int then . else
             .[$k] as $e | ($im | lw) as $iw | ($im | lh) as $ih
             | if ($e.x < $iw and $e.x + ($e | lw) > 0 and $e.y < $ih and $e.y + ($e | lh) > 0)                 # overlaps the laptop screen
                  or ([ .[] | select(.name != $e.name and .enabled and .mirror == "") | select(
                        (.x + lw == $e.x or $e.x + ($e | lw) == .x) and .y < $e.y + ($e | lh) and $e.y < .y + lh
                        or (.y + lh == $e.y or $e.y + ($e | lh) == .y) and .x < $e.x + ($e | lw) and $e.x < .x + lw) ] | length) == 0
               then .[$k].x = ([ .[] | select(.name != $e.name and .enabled and .mirror == "") | .x + lw ] | max) | .[$k].y = 0
               else . end
           end)
       else . end)
    | .[] | line')"
  tmp="$(mktemp)"; printf '%s\n' "$lines" > "$tmp"
  if eval_file "$tmp"; then merge "$tmp"; rm -f "$tmp"; echo ok; else rm -f "$tmp"; return 1; fi
}

case "${1:-menu}" in
  json)    json ;;
  records) records ;;
  apply)   apply "$2" ;;
  keep)
    if [ -f "$TRY.reset" ]; then rm -f "$FILE" "$STATE/display-mode.tsv" "$TRY.reset" "$TRY"
    elif [ -f "$TRY" ]; then merge "$TRY"; rm -f "$TRY"; fi
    echo ok ;;
  revert)
    rm -f "$TRY" "$TRY.reset"
    [ -s "$PREV" ] && eval_file "$PREV"
    echo ok ;;
  reset)
    lines="$(json | jq -r '[.[] | select(.modes | length > 0)] | to_entries | .[] | [ .value.name, "preferred", (if .key == 0 then "0x0" else "auto-right" end), "1", "0", "", "1", "", "8", "" ] | join("\t")')"
    apply "$lines" && touch "$TRY.reset" ;;
  mode)    mode "$2" ;;
  menu)    qs -p "$HOME/.config/hypr/theme/quickshell/shell.qml" ipc call settings openPage 0 >/dev/null 2>&1 \
             || notify-send "Display" "Open Settings (SUPER + I) > Display" 2>/dev/null ;;
  *) echo "Usage: $0 json | records | apply <lines> | keep | revert | reset | mode <internal|mirror|extend|external> | menu"; exit 1 ;;
esac
