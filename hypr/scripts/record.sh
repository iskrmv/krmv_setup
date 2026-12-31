#!/bin/sh
# Screen recorder (wf-recorder). Videos go to ~/Videos/Recordings; when one is finished it is also on the clipboard as a file.
#   record.sh toggle                                       the shortcut: open the recorder panel, or stop the running recording
#   record.sh start area|screen off|computer|mic|both      start (the panel does this)
#   record.sh stop
#   record.sh status                                       "<start time> <x,y WxH or screen>" while recording, nothing otherwise
#   record.sh get                                          the last choice: "area off"
# The panel, the red dot with the time and the frame around the area are drawn by the bar (theme/quickshell/Recorder.qml).
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
RUN="${XDG_RUNTIME_DIR:-/tmp}/krmv-record"
SHELL_QML="$HOME/.config/hypr/theme/quickshell/shell.qml"
OUT="${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings"

bar() { qs -p "$SHELL_QML" ipc call recorder "$@" >/dev/null 2>&1; }
running() { [ -f "$RUN/pid" ] && kill -0 "$(cat "$RUN/pid")" 2>/dev/null; }

# Computer sound and microphone together: a temporary mixer that both are played into. It disappears with the recording.
mods=""
load() { m="$(pactl load-module "$@" 2>/dev/null)" && mods="$m $mods"; }
sound_source() {
  sink="$(pactl get-default-sink 2>/dev/null)"; mic="$(pactl get-default-source 2>/dev/null)"
  case "$1" in
    computer) [ -n "$sink" ] && src="$sink.monitor" ;;
    mic)      src="$mic" ;;
    both)
      load module-null-sink sink_name=krmv_record sink_properties=device.description=Recording
      [ -n "$sink" ] && load module-loopback source="$sink.monitor" sink=krmv_record latency_msec=30
      [ -n "$mic" ] && [ "$mic" != "$sink.monitor" ] && load module-loopback source="$mic" sink=krmv_record latency_msec=30
      src="krmv_record.monitor" ;;
  esac
}
# shellcheck disable=SC2329
cleanup() {
  for m in $mods; do pactl unload-module "$m" 2>/dev/null; done
  rm -rf "$RUN"
  bar refresh
}

start() {
  running && exit 0
  what="$1"; sound="$2"
  case "$what" in area|screen) ;; *) what=area ;; esac
  case "$sound" in off|computer|mic|both) ;; *) sound=off ;; esac
  mkdir -p "$STATE"; echo "$what $sound" > "$STATE/record.conf"
  command -v wf-recorder >/dev/null 2>&1 || { notify-send -a "Screen recorder" "Cannot record" "wf-recorder is not installed"; exit 1; }

  geom="screen"
  if [ "$what" = area ]; then
    pidof slurp >/dev/null 2>&1 && exit 0
    geom="$(slurp -d -b '#1a1b2680' -c '#f7768eff' -s '#00000000' -w 2)"
    [ -n "$geom" ] || exit 0
    # video needs even sizes; a click without dragging is not an area
    geom="$(printf '%s' "$geom" | sed 's/[,x ]/ /g' | awk '{ w = $3 - $3 % 2; h = $4 - $4 % 2; if (w >= 32 && h >= 32) printf "%d,%d %dx%d", $1, $2, w, h }')"
    [ -n "$geom" ] || exit 0
    set -- -g "$geom"
  else
    mon="$(hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .name' | head -n1)"
    set -- ${mon:+-o "$mon"}
  fi

  mkdir -p "$RUN" "$OUT"
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM
  src=""; [ "$sound" = off ] || sound_source "$sound"
  [ -n "$src" ] && set -- "$@" --audio-backend=pulse "--audio=$src"
  file="$OUT/$(date +%Y-%m-%d_%H-%M-%S).mp4"

  # the colours are converted for video AND the file says how: without the second half players show them pale
  set -- "$@" -F "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -p color_range=tv -p colorspace=bt709 -p color_primaries=bt709 -p color_trc=bt709
  # An NVIDIA card encodes the video itself (games keep their speed). When that does not work, the processor does it.
  encoders="x264"
  [ -e /dev/nvidia0 ] && encoders="nvenc x264"
  code=1
  for enc in $encoders; do
    case "$enc" in
      nvenc) wf-recorder -y -f "$file" -r 60 --no-dmabuf -c h264_nvenc -p preset=p4 -p rc=vbr -p cq=21 "$@" > "$RUN/log" 2>&1 < /dev/null & ;;
      x264)  wf-recorder -y -f "$file" -r 60 -c libx264 -p preset=veryfast -p crf=20 "$@" > "$RUN/log" 2>&1 < /dev/null & ;;
    esac
    pid=$!
    echo "$pid" > "$RUN/pid"; echo "$(date +%s) $geom" > "$RUN/info"
    bar refresh
    began="$(date +%s)"
    wait "$pid"; code=$?
    [ -e "$RUN/stop" ] && break
    [ $(( $(date +%s) - began )) -ge 3 ] && break        # it ran and ended by itself: not an encoder that refused to start
    rm -f "$file"
  done

  log="$(tail -n 1 "$RUN/log" 2>/dev/null)"
  cleanup; trap - EXIT
  if [ ! -s "$file" ]; then
    rm -f "$file"
    notify-send -a "Screen recorder" -u critical "Recording failed" "${log:-wf-recorder stopped with code $code}"
    exit 1
  fi
  printf 'file://%s\r\n' "$(printf '%s' "$file" | sed 's/%/%25/g; s/ /%20/g')" | wl-copy -t text/uri-list
  thumb="${XDG_RUNTIME_DIR:-/tmp}/krmv-record.jpg"
  ffmpeg -v quiet -y -i "$file" -frames:v 1 -vf "scale=-2:240" "$thumb" < /dev/null || thumb="video-x-generic"
  act="$(timeout 60 notify-send -a "Screen recorder" -i "$thumb" -A default=Play -A folder="Open folder" "Recording saved" "$(basename "$file")")"
  case "$act" in
    default) exec xdg-open "$file" ;;
    folder)  exec sh "$(dirname "$0")/open-default.sh" files "$OUT" ;;
  esac
}

case "${1:-toggle}" in
  toggle) if running; then sh "$0" stop; else bar panel; fi ;;
  start)  start "$2" "$3" ;;
  stop)   running || exit 0; touch "$RUN/stop"; kill -INT "$(cat "$RUN/pid")" ;;
  status) running && cat "$RUN/info" ;;
  get)    cat "$STATE/record.conf" 2>/dev/null || echo "area off" ;;
  *)      echo "Usage: $0 toggle | start area|screen off|computer|mic|both | stop | status | get"; exit 1 ;;
esac
exit 0
