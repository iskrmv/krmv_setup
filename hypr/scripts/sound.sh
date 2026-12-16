#!/bin/sh
# sound.sh - Settings > Sound (PipeWire through pactl).
#   sound.sh state                          JSON: outputs, inputs, cards (profiles), apps (playing streams), defaults, boost
#   sound.sh default output|input <name>    where sound goes / which microphone is used (moves the playing apps too)
#   sound.sh volume output|input <name> <percent>
#   sound.sh balance <output> <-100..100>   left / right
#   sound.sh mute output|input <name>       toggles
#   sound.sh port output|input <name> <port>   e.g. speakers / headphones on the same card
#   sound.sh profile <card> <profile>       e.g. HDMI, stereo, a headset's "HFP" (microphone) or "A2DP" (good sound)
#   sound.sh app-volume <stream id> <percent> | app-mute <stream id> | app-move <stream id> <output>
#   sound.sh boost on|off                   let the volume sliders in Settings go up to 150%
STATE="${KRMV_STATE:-$HOME/.local/state/krmv-setup}"
mkdir -p "$STATE"
pct() { case "$1" in ''|*[!0-9]*) echo 0 ;; *) [ "$1" -gt 150 ] && echo 150 || echo "$1" ;; esac; }

state() {
  boost=false; [ -e "$STATE/sound-boost" ] && boost=true
  ds="$(pactl get-default-sink 2>/dev/null)"; dsrc="$(pactl get-default-source 2>/dev/null)"
  sinks="$(pactl --format=json list sinks 2>/dev/null)"; [ -n "$sinks" ] || sinks='[]'
  sources="$(pactl --format=json list sources 2>/dev/null)"; [ -n "$sources" ] || sources='[]'
  cards="$(pactl --format=json list cards 2>/dev/null)"; [ -n "$cards" ] || cards='[]'
  apps="$(pactl --format=json list sink-inputs 2>/dev/null)"; [ -n "$apps" ] || apps='[]'
  jq -n -c --argjson sinks "$sinks" --argjson sources "$sources" --argjson cards "$cards" --argjson apps "$apps" \
     --arg ds "$ds" --arg dsrc "$dsrc" --argjson boost "$boost" '
    def vol: [ (.volume // {}) | to_entries[] | .value.value_percent | rtrimstr("%") | tonumber ] ;
    def avg: (if length == 0 then 0 else max end);
    def balance: (.volume // {}) as $v
      | (($v["front-left"].value_percent // "0%") | rtrimstr("%") | tonumber) as $l
      | (($v["front-right"].value_percent // "0%") | rtrimstr("%") | tonumber) as $r
      | if ($v | has("front-left")) and ($v | has("front-right")) and ($l + $r) > 0
        then (((($r - $l) / ([$l, $r] | max)) * 100) | round) else 0 end;
    def dev: { name, desc: (.description // .name), volume: (vol | avg), mute: (.mute // false), balance: balance,
               ports: [ (.ports // [])[] | { name, desc: (.description // .name), available: ((.availability // "") != "not available") } ],
               port: (.active_port // "") };
    { boost: $boost, defaultOutput: $ds, defaultInput: $dsrc,
      outputs: [ $sinks[] | dev ],
      inputs: [ $sources[] | select((.monitor_source // "") == "" and ((.name // "") | endswith(".monitor") | not)) | dev ],
      cards: [ $cards[] | { name, desc: (.properties["device.description"] // .name), active: (.active_profile // ""),
                            profiles: [ (.profiles // {}) | to_entries[] | select(.value.available != false)
                                        | { name: .key, desc: (.value.description // .key) } ] } | select(.profiles | length > 1) ],
      apps: [ $apps[] | { id: .index,
                          name: (.properties["application.name"] // .properties["application.process.binary"] // .properties["media.name"] // "App"),
                          media: (.properties["media.name"] // ""), volume: (vol | avg), mute: (.mute // false),
                          output: (.sink as $s | ([ $sinks[] | select(.index == $s) | .name ][0] // "")) } ] }' 2>/dev/null \
    || echo '{"boost":false,"defaultOutput":"","defaultInput":"","outputs":[],"inputs":[],"cards":[],"apps":[]}'
}

kind() { case "$1" in output) echo sink ;; input) echo source ;; *) echo "use output or input" >&2; exit 1 ;; esac; }

case "${1:-state}" in
  state) state ;;
  default)
    k="$(kind "$2")"; pactl "set-default-$k" "$3"
    # the apps that are playing / recording move along (PipeWire keeps a stream on the device it started on otherwise)
    if [ "$k" = sink ]; then pactl list short sink-inputs 2>/dev/null | cut -f1 | while read -r i; do pactl move-sink-input "$i" "$3" 2>/dev/null; done
    else pactl list short source-outputs 2>/dev/null | cut -f1 | while read -r i; do pactl move-source-output "$i" "$3" 2>/dev/null; done; fi ;;
  volume) k="$(kind "$2")"; pactl "set-$k-volume" "$3" "$(pct "$4")%" ;;
  balance)
    v="$(pactl --format=json list sinks 2>/dev/null | jq -r --arg n "$2" '[.[] | select(.name == $n) | .volume | to_entries[] | .value.value_percent | rtrimstr("%") | tonumber] | max // 50')"
    b="$3"; case "$b" in -*) l="$v"; r=$(( v * (100 + b) / 100 )) ;; *) r="$v"; l=$(( v * (100 - b) / 100 )) ;; esac
    pactl set-sink-volume "$2" "$l%" "$r%" ;;
  mute)  k="$(kind "$2")"; pactl "set-$k-mute" "$3" toggle ;;
  port)  k="$(kind "$2")"; pactl "set-$k-port" "$3" "$4" ;;
  profile) pactl set-card-profile "$2" "$3" ;;
  app-volume) pactl set-sink-input-volume "$2" "$(pct "$3")%" ;;
  app-mute)   pactl set-sink-input-mute "$2" toggle ;;
  app-move)   pactl move-sink-input "$2" "$3" ;;
  boost) if [ "$2" = on ]; then : > "$STATE/sound-boost"; else rm -f "$STATE/sound-boost"; fi ;;
  *) echo "Usage: $0 state | default|volume|mute|port ... | balance <output> <n> | profile <card> <profile> | app-volume|app-mute|app-move ... | boost on|off"; exit 1 ;;
esac
