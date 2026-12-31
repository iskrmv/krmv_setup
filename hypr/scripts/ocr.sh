#!/bin/sh
# ocr.sh <picture>: reads the text in a picture (tesseract) and puts it on the clipboard. screenshot.sh text calls it with the area you selected.
SHELL_QML="$HOME/.config/hypr/theme/quickshell/shell.qml"
say() { qs -p "$SHELL_QML" ipc call osd message "$1" "$2" "$3" >/dev/null 2>&1 || notify-send "$2" "$3"; }
[ -f "$1" ] || { echo "Usage: $0 <picture>"; exit 1; }
command -v tesseract >/dev/null 2>&1 || { say text "Text recognition is not installed" "tesseract"; exit 1; }

# every installed language of this list is recognised at the same time
have="$(tesseract --list-langs 2>/dev/null)"
langs=""
for l in eng rus; do printf '%s\n' "$have" | grep -qx "$l" && langs="${langs:+$langs+}$l"; done
[ -n "$langs" ] || { say text "Text recognition has no language data" "tesseract-data-eng"; exit 1; }

# Letters on a screen are small and often light on dark; tesseract wants big dark letters on white.
pic="$1"
im="$(command -v magick || command -v convert)"
if [ -n "$im" ]; then
  big="$(mktemp --suffix=.png)"; trap 'rm -f "$big"' EXIT
  dark="$("$im" "$1" -colorspace Gray -format '%[fx:median<0.5]' info: 2>/dev/null)"
  neg=""; [ "$dark" = 1 ] && neg="-negate"
  # shellcheck disable=SC2086
  "$im" "$1" -colorspace Gray $neg -resize 300% -normalize -bordercolor white -border 30 "$big" 2>/dev/null && pic="$big"
fi

text="$(tesseract "$pic" stdout -l "$langs" --psm 6 --dpi 300 2>/dev/null | tr -d '\f' | sed 's/[[:space:]]*$//; /^$/d')"      # (it puts empty lines between lines that stand a little apart)
[ -n "$text" ] || { say text "No text found" ""; exit 0; }
printf '%s' "$text" | wl-copy
say text "Text copied" "$(printf '%s' "$text" | tr '\n' ' ' | cut -c1-80)"
