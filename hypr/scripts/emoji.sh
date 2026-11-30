#!/bin/sh
# Emoji picker (rofi). The bundled list has every emoji (with skin tones, flags, ZWJ sequences) plus search keywords,
# so "laugh", "lol", "heart", "fire" ... all work. The chosen emoji is copied to the clipboard.
# Search: type letters and emoji whose NAME starts with them come first ("fir" -> fire, fireworks, fire engine ...);
# below them come the looser guesses (a word later in the name, or a keyword: "laugh" finds the laughing faces).
# How: rofi ranks by the visible name only; the keywords are hidden "meta" text that is searched but not ranked, and the
# emoji is shown first (columns 2,1) although the name comes first in the row.
list="$HOME/.config/hypr/data/emoji.txt"
[ -f "$list" ] || { notify-send "Emoji picker" "Missing $list"; exit 1; }
sel=$(awk '{
    rest = $0; emoji = rest; sub(/ .*$/, "", emoji); sub(/^[^ ]+ /, "", rest)
    name = rest; kw = ""
    if (match(rest, / · /)) { name = substr(rest, 1, RSTART - 1); kw = substr(rest, RSTART + RLENGTH) }   # match() and substr() count the same way in every awk
    printf "%s\t%s\001meta\002%s\n", name, emoji, kw
  }' "$list" | tr '\001\002' '\000\037' |
  rofi -dmenu -i -p "Emoji" -matching normal -sort -sorting-method fzf \
    -display-column-separator '\t' -display-columns 2,1) || exit 0
emoji=$(printf '%s' "$sel" | cut -f2)
[ -n "$emoji" ] && printf '%s' "$emoji" | wl-copy && notify-send -t 2000 "Copied" "$emoji"
