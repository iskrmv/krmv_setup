#!/bin/sh
# yazi-open.sh <files...> - what Enter does in yazi (see theme/yazi/yazi.toml): each file opens with the app chosen in Settings > Apps.
exec python3 "$HOME/.config/hypr/scripts/default-apps.py" open "$@"
